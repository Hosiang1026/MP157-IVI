#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
OUT=/mnt/d/Github/MP157-IVI/out/boot-splash
mkdir -p "$OUT"
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
SCP=(scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)

"${SSH[@]}" "root@$BOARD" 'killall -9 mxapp2 mxapp ivi-shell 2>/dev/null; sleep 1; echo 0 >/sys/class/graphics/fb0/blank; cd /opt/ivi; nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &'

"${SSH[@]}" "root@$BOARD" 'python3 -' <<'PY'
import time
w,h=1024,600
def dump(path):
    bpp=int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
    raw=open("/dev/fb0","rb").read(w*h*(bpp//8))
    out=open(path,"wb")
    out.write(f"P6\n{w} {h}\n255\n".encode())
    for i in range(0,len(raw),2):
        v=raw[i]|(raw[i+1]<<8)
        out.write(bytes((((v>>11)&0x1f)*255//31,((v>>5)&0x3f)*255//63,(v&0x1f)*255//31)))
    out.close()
time.sleep(1.5)
dump("/tmp/boot-splash-1.ppm")
print("cap1")
time.sleep(1.0)
dump("/tmp/boot-splash-2.ppm")
print("cap2")
time.sleep(1.0)
dump("/tmp/boot-splash-3.ppm")
print("cap3")
PY

for n in 1 2 3; do
  "${SCP[@]}" "root@$BOARD:/tmp/boot-splash-$n.ppm" "$OUT/0$n.ppm"
done

python3 - <<PY
from pathlib import Path
import struct, zlib
out = Path("$OUT")
for name in ["01","02","03"]:
    data = (out/f"{name}.ppm").read_bytes()
    i=0; nl=0
    while nl<3:
        if data[i]==10: nl+=1
        i+=1
    raw=data[i:]; w,h=1024,600
    def chunk(t,d):
        return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
    img=b"".join(b"\x00"+raw[y*w*3:(y+1)*w*3] for y in range(h))
    png=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(img,3))+chunk(b"IEND",b"")
    (out/f"{name}.png").write_bytes(png)
    print(name, "png", len(png))
PY

"${SSH[@]}" "root@$BOARD" 'ps | grep ivi-shell | grep -v grep || true; head -n 30 /tmp/ivi-shell.log'
