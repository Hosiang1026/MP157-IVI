#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
python3 - <<'PY'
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
else:
  for i in range(0,len(raw),4):
    b,g,r,a=raw[i],raw[i+1],raw[i+2],raw[i+3]
    out.write(bytes((r,g,b)))
out.close()
print('ok',bpp)
PY
REMOTE
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "root@$BOARD:/tmp/fb.ppm" /tmp/mp157-fb.ppm
python3 - <<'PY'
from pathlib import Path
import struct,zlib
data=Path('/tmp/mp157-fb.ppm').read_bytes()
nl=0;i=0
while nl<3:
  if data[i]==10: nl+=1
  i+=1
raw=data[i:]; w,h=1024,600
def chunk(t,d):
  return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
raw_img=b''.join(b'\x00'+raw[y*w*3:(y+1)*w*3] for y in range(h))
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(raw_img,6))+chunk(b'IEND',b'')
Path('/mnt/d/Github/MP157-IVI/mp157-fb.png').write_bytes(png)
print('png ok')
PY
