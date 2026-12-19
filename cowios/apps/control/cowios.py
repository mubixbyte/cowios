#!/usr/bin/env python3
"""Local remote control for CowiOS on the Pixel 5 USB network."""
import argparse
import hmac
import json
import os
from pathlib import Path
import re
import secrets
import shlex
import socket
import struct
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import zlib

PHONE = "192.168.7.2"
PROBE = "/var/local/scratch/cowios-control-probe"
SIZE = (1080, 2340)
BUNDLE = re.compile(r"[A-Za-z0-9][A-Za-z0-9.-]{2,127}")
HERE = Path(__file__).resolve().parent


def bounded(value, lower, upper, name):
    if type(value) is not int or not lower <= value <= upper:
        raise ValueError(f"{name}: expected an integer in {lower}..{upper}")
    return value


def png_from_ppm(data):
    header = b"P6\n360 780\n255\n"
    if not data.startswith(header) or len(data) != len(header) + 360 * 780 * 3:
        raise ValueError("incomplete or invalid screen frame")

    def chunk(kind, payload):
        return (struct.pack(">I", len(payload)) + kind + payload
                + struct.pack(">I", zlib.crc32(kind + payload)))

    pixels = data[len(header):]
    rows = b"".join(b"\0" + pixels[i:i + 1080] for i in range(0, len(pixels), 1080))
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", 360, 780, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows, 2)) + chunk(b"IEND", b""))


class Phone:
    def __init__(self, key, known_hosts):
        self.ssh = [
            "ssh", "-i", str(key), "-o", "IdentitiesOnly=yes", "-o", "BatchMode=yes",
            "-o", "StrictHostKeyChecking=yes", "-o", f"UserKnownHostsFile={known_hosts}",
            "-o", "ConnectTimeout=3", f"root@{PHONE}",
        ]
        self.lock = threading.Lock()

    def run(self, command, data=None):
        with self.lock:
            reply = subprocess.run(self.ssh + [command], input=data, capture_output=True, timeout=9)
        if reply.returncode:
            message = reply.stderr.decode(errors="replace").strip()
            if not message and command.startswith("/var/local/bin/openapp "):
                message = reply.stdout.decode(errors="replace").strip()[:420]
            if not message and command.startswith(f"{PROBE} "):
                message = "CowiOS probe unavailable; run cowios.py install"
            raise RuntimeError(message or f"phone command returned {reply.returncode}")
        return reply.stdout

    def install(self, binary):
        data = binary.read_bytes()
        if not 0 < len(data) <= 1024 * 1024 or data[:4] != b"\xcf\xfa\xed\xfe":
            raise ValueError("expected the compiled arm64 CowiOS probe")
        staged = PROBE + ".new"
        self.run(f"test -d /var/local/scratch && test ! -L /var/local/scratch && "
                 f"(set -C; umask 077; /var/local/bin/toybox cat > {staged}) && "
                 f"/var/local/bin/toybox chmod 700 {staged} && "
                 f"/var/local/bin/toybox mv {staged} {PROBE}", data)
        return self.metrics()

    def screen(self):
        return png_from_ppm(self.run(f"{PROBE} screen"))

    def metrics(self):
        return self.parse_metrics(self.run(f"{PROBE} metrics"))

    @staticmethod
    def parse_metrics(data):
        return {key: int(value) for key, value in (line.split() for line in data.decode().splitlines())}

    def set_framehold(self, value):
        bounded(value, 0, 80, "framehold")
        return self.parse_metrics(self.run(f"{PROBE} set framehold {value}"))

    def control(self, action, args):
        if action == "torch":
            if len(args) != 1:
                raise ValueError("expected one torch level")
            level = bounded(args[0], 0, 1000, "torch level")
            return self.parse_metrics(self.run(f"{PROBE} set torch {level}"))
        if action == "open":
            if len(args) != 1 or not isinstance(args[0], str) or not BUNDLE.fullmatch(args[0]):
                raise ValueError("expected one application bundle identifier")
            result = self.run("/var/local/bin/openapp " + shlex.quote(args[0]))
            return {"launched": result.decode(errors="replace").strip()}
        if action not in ("tap", "swipe") or len(args) != (2 if action == "tap" else 5):
            raise ValueError("invalid gesture")
        for i, arg in enumerate(args):
            if i == 4:
                bounded(arg, 80, 1500, "duration in milliseconds")
            else:
                bounded(arg, 0, SIZE[i % 2] - 1, "screen coordinate")
        message = " ".join([action] + [str(x) for x in args]).encode()
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.sendto(message, (PHONE, 5141))
        return {"sent": action}


def measure(seconds):
    records = []
    end = time.monotonic() + seconds
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        try:
            sock.bind(("0.0.0.0", 5140))
        except OSError as error:
            raise RuntimeError("UDP 5140 is busy; stop the existing CowiOS log listener") from error
        sock.settimeout(.35)
        # Read the physical panel counter separately from published frames.
        sock.sendto(b"p fc", (PHONE, 5141))
        while time.monotonic() < end:
            try:
                chunk, sender = sock.recvfrom(65536)
            except TimeoutError:
                continue
            if sender[0] != PHONE:
                continue
            for line in chunk.decode(errors="replace").splitlines():
                scan = re.search(r"SWEET SCANOUT: 5s frames: latches (\d+)", line)
                blit = re.search(r"SWEET FB: 5s: swaps \d+ shown (\d+)", line)
                panel = re.search(r"intf frame_count .*? = ([0-9.]+) Hz", line)
                if scan or blit:
                    records.append({
                        "path": "scanout" if scan else "blit",
                        "fps_over_5s": int((scan or blit)[1]) / 5,
                        "kernel": line,
                    })
                elif panel:
                    records.append({"path": "panel", "measured_hz": float(panel[1]), "kernel": line})
    return records


def serve(phone, port):
    token = secrets.token_urlsafe(32)
    html = (HERE / "control.html").read_text(encoding="utf-8").replace("__LOCAL_TOKEN__", token).encode()
    address = f"127.0.0.1:{port}"

    class Handler(BaseHTTPRequestHandler):
        def reply(self, status, payload, mime="application/json"):
            if mime == "application/json":
                payload = json.dumps(payload, ensure_ascii=False).encode()
            self.send_response(status)
            self.send_header("Content-Type", mime)
            self.send_header("Content-Length", str(len(payload)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Content-Security-Policy",
                             "default-src 'none'; script-src 'nonce-" + token +
                             "'; style-src 'unsafe-inline'; img-src blob:; connect-src 'self'; frame-ancestors 'none'")
            self.end_headers()
            self.wfile.write(payload)

        def authorized(self):
            return hmac.compare_digest(self.headers.get("X-CowiOS-Token", ""), token)

        def do_GET(self):
            if self.headers.get("Host") != address:
                self.reply(403, {"error": "use the local address printed by CowiOS"}); return
            if self.path == "/":
                self.reply(200, html, "text/html; charset=utf-8"); return
            if not self.authorized():
                self.reply(403, {"error": "local session token required"}); return
            try:
                if self.path == "/api/screen":
                    self.reply(200, phone.screen(), "image/png")
                elif self.path == "/api/metrics":
                    self.reply(200, phone.metrics())
                else:
                    self.reply(404, {"error": "unknown endpoint"})
            except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
                self.reply(503, {"error": str(error)})

        def do_POST(self):
            if self.headers.get("Host") != address or not self.authorized():
                self.reply(403, {"error": "local session token required"}); return
            if self.path != "/api/control":
                self.reply(404, {"error": "unknown endpoint"}); return
            try:
                length = int(self.headers.get("Content-Length", 0))
                if not 0 < length <= 2048:
                    raise ValueError("invalid control request length")
                body = json.loads(self.rfile.read(length))
                if not isinstance(body, dict) or not isinstance(body.get("action"), str) or not isinstance(body.get("args"), list):
                    raise ValueError("invalid control request")
                self.reply(200, phone.control(body["action"], body["args"]))
            except ValueError as error:
                self.reply(400, {"error": str(error)})
            except (OSError, RuntimeError, subprocess.TimeoutExpired) as error:
                self.reply(503, {"error": str(error)})

        def log_message(self, *_):
            pass

    with ThreadingHTTPServer(("127.0.0.1", port), Handler) as web:
        print(f"http://{address}", flush=True)
        web.serve_forever()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--key", type=Path, default=Path.home() / ".ssh/cowios_phone")
    parser.add_argument("--known-hosts", type=Path, default=Path.home() / ".ssh/phone_known")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("status")
    torch = commands.add_parser("torch", help="set the flashlight level (0 is off)")
    torch.add_argument("level", type=int)
    install = commands.add_parser("install")
    install.add_argument("binary", type=Path, nargs="?", default=HERE / "cowios-probe")
    screen = commands.add_parser("shot")
    screen.add_argument("output", type=Path)
    for name, values in (("tap", ("x", "y")), ("swipe", ("x1", "y1", "x2", "y2", "ms"))):
        p = commands.add_parser(name)
        for value in values:
            p.add_argument(value, type=int)
    app = commands.add_parser("open")
    app.add_argument("bundle")
    stats = commands.add_parser("measure")
    stats.add_argument("--seconds", type=int, default=12)
    change = commands.add_parser("framehold")
    change.add_argument("value", type=int)
    viewer = commands.add_parser("serve")
    viewer.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()
    phone = Phone(args.key.expanduser(), args.known_hosts.expanduser())

    if args.command == "shot":
        image = phone.screen()
        with args.output.open("xb") as output:
            output.write(image)
        print(args.output.resolve())
        return
    if args.command == "serve":
        serve(phone, bounded(args.port, 1024, 65535, "port"))
        return
    actions = {
        "status": lambda: phone.metrics(), "install": lambda: phone.install(args.binary),
        "tap": lambda: phone.control("tap", [args.x, args.y]),
        "swipe": lambda: phone.control("swipe", [args.x1, args.y1, args.x2, args.y2, args.ms]),
        "open": lambda: phone.control("open", [args.bundle]),
        "measure": lambda: measure(bounded(args.seconds, 5, 45, "seconds")),
        "framehold": lambda: phone.set_framehold(args.value),
        "torch": lambda: phone.control("torch", [args.level]),
    }
    print(json.dumps(actions[args.command](), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
    except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
