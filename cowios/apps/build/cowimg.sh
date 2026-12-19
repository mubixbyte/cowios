#!/bin/bash
# cowimg.sh NAME CMDLINE...: payload + shim (CowiOS splash) for work/boot/kernel-cow
set -e; cd /root/redfin/rc2; P=/root/redfin/rc2/work/boot; n=$1; shift
export MKBOOTIMG="python3 /root/redfin-build/src/mkbootimg/mkbootimg.py" AVBTOOL="python3 /root/redfin-build/src/avb/avbtool.py"
echo "$*" > $P/$n.cmdline
python3 -I tools/mkpayload.py $P/kernel-cow $P/redfin-hi.adt $P/$n.payload --cmdline "$*" --gpufw /mnt/d/iOSEmu/redfin/recon/fw >/dev/null
SHIM_CFLAGS=-DSHIM_COWSPLASH shim/build.sh $P/$n.payload $P/$n.img >/dev/null
cp $P/$n.img /mnt/d/iOSEmu/redfin/images/; echo "$n: ${#*} chars"
