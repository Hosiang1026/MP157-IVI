#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
echo bpp=$(cat /sys/class/graphics/fb0/bits_per_pixel)
echo stride=$(cat /sys/class/graphics/fb0/stride)
tr '\0' '\n' </proc/$(ps | awk '/\.\/ivi-shell/ && !/awk/{print $1;exit}')/environ 2>/dev/null | grep -E 'FORCE888|QSG_|FONT|EGLFS' || true
# go home
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,41)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
tap(512,585); time.sleep(0.8)
fd.close()
PY
python3 - <<'PY'
w,h=1024,600
bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
out=open('/tmp/fb.ppm','wb'); out.write(f'P6\n{w} {h}\n255\n'.encode())
if bpp==16:
  for i in range(0,len(raw),2):
    v=raw[i]|(raw[i+1]<<8)
    out.write(bytes((((v>>11)&0x1f)*255//31,((v>>5)&0x3f)*255//63,(v&0x1f)*255//31)))
else:
  for i in range(0,len(raw),4):
    b,g,r,a=raw[i],raw[i+1],raw[i+2],raw[i+3]
    out.write(bytes((r,g,b)))
out.close(); print('dumped bpp',bpp)
PY
REMOTE
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "root@$BOARD:/tmp/fb.ppm" /tmp/mp157-fb.ppm
python3 - <<'PY'
from pathlib import Path
import struct,zlib
data=Path('/tmp/mp157-fb.ppm').read_bytes(); nl=0;i=0
while nl<3:
  if data[i]==10: nl+=1
  i+=1
raw=data[i:]; w,h=1024,600
def chunk(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
img=b''.join(b'\x00'+raw[y*w*3:(y+1)*w*3] for y in range(h))
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(img,3))+chunk(b'IEND',b'')
Path('/mnt/d/Github/MP157-IVI/mp157-fb.png').write_bytes(png)
print('png')
PY
