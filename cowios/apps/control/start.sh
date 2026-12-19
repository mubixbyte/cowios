#!/usr/bin/env bash
set -eu
directory=$(cd "$(dirname "$0")" && pwd)
python3 -B "$directory/cowios.py" install
exec python3 -B "$directory/cowios.py" serve --port 8765
