#!/usr/bin/env python3
# addflash.py IN.adt OUT.adt : add /product/camera "flash" = u32(1) (what mkadt.py --flash sets: MobileGestalt camera-flash)
import struct, sys
sys.path.insert(0, '/root/redfin/cowios-public-20261211/source/tools')
import adt
buf = open(sys.argv[1], 'rb').read()
root = adt.parse(buf)[0]
def name(n):
    for k, f, v in n.props:
        if k == 'name': return v.rstrip(b'\0').decode()
def find(n, path):
    if not path: return n
    for c in n.children:
        if name(c) == path[0]: return find(c, path[1:])
cam = find(root, ['product', 'camera'])
assert cam is not None, 'no /product/camera'
print('before:', [k for k, f, v in cam.props])
if not any(k == 'flash' for k, f, v in cam.props):
    cam.props.append(('flash', 0, struct.pack('<I', 1)))
out = adt.serialize(root)
assert adt.serialize(adt.parse(out)[0]) == out
print('after:', [k for k, f, v in find(adt.parse(out)[0], ['product', 'camera']).props], len(buf), '->', len(out))
open(sys.argv[2], 'wb').write(out)
