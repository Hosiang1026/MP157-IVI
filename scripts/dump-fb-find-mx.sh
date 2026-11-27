#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
OUT=/tmp/mp157-fb.ppm
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
echo ===bits===
cat /sys/class/graphics/fb0/bits_per_pixel
cat /sys/class/graphics/fb0/virtual_size
cat /sys/class/graphics/fb0/stride
# qml modules
echo ===qml-ivi===
find /opt/ivi -path '*IviShell*' 2>/dev/null | head
ls -la /opt/ivi/qt/qml/ 2>/dev/null
ls /opt/ivi/qt/qml/QtQuick/Controls/ 2>/dev/null | head
ls /opt/ivi/qt/qml/QtQuick/Controls/Basic 2>/dev/null | head
# find mxapp start
echo ===mx-start===
find /etc /root /home /usr/share /opt -name '*mxapp*' 2>/dev/null
strings /etc/init.d/rcS 2>/dev/null | grep -i mx || true
grep -RIn mxapp /etc/init.d /etc/rcS.d /etc/rc5.d /etc/rc3.d /etc/profile /etc/profile.d /etc/inittab /root/.profile /root/.bashrc /usr/lib/systemd 2>/dev/null | head
ps | grep -v grep | grep mx || echo mx-dead
# dump fb as ppm via python
python3 - <<'PY'
import struct
w,h=1024,600
bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
out=open('/tmp/fb.ppm','wb')
out.write(f'P6\n{w} {h}\n255\n'.encode())
if bpp==16:
  for i in range(0,len(raw),2):
    v=raw[i]|(raw[i+1]<<8)
    r=((v>>11)&0x1f)*255//31
    g=((v>>5)&0x3f)*255//63
    b=(v&0x1f)*255//31
    out.write(bytes((r,g,b)))
elif bpp==32:
  # assume ARGB/XRGB little
  for i in range(0,len(raw),4):
    b,g,r,a=raw[i],raw[i+1],raw[i+2],raw[i+3]
    out.write(bytes((r,g,b)))
else:
  out.write(raw[:w*h*3])
out.close()
print('wrote /tmp/fb.ppm bpp',bpp,'size',len(raw))
# uniqueness
s=set(raw[i:i+2] for i in range(0,min(len(raw),200000),2)) if bpp==16 else set()
print('unique16_sample',len(s))
PY
ls -l /tmp/fb.ppm
REMOTE
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "root@$BOARD:/tmp/fb.ppm" "$OUT"
echo saved:$OUT
# convert if possible
if command -v convert >/dev/null; then
  convert "$OUT" /tmp/mp157-fb.png && echo png:/tmp/mp157-fb.png
elif command -v python3 >/dev/null; then
  python3 - <<'PY'
from pathlib import Path
p=Path('/tmp/mp157-fb.ppm')
data=p.read_bytes()
# skip heade
nl=0; i=0
while nl<3:
  if data[i]==10: nl+=1
  i+=1
raw=data[i:]
# write simple PNG via zlib
import struct,zlib
w,h=1024,600
def chunk(t,d):
  return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
raw_img=b''.join(b'\x00'+raw[y*w*3:(y+1)*w*3] for y in range(h))
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(raw_img,9))+chunk(b'IEND',b'')
Path('/mnt/d/Github/MP157-IVI/mp157-fb.png').write_bytes(png)
print('png written')
PY
fi
