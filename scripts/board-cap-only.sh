#!/bin/sh
set +e
echo clear >/tmp/ivi-wx-preview
sleep 1
python3 - <<'PY'
import struct,time
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,61)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
tap(512,585)
time.sleep(0.8)
fd.close()
PY
python3 - <<'PY'
w,h=1024,600
bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
out=open('/tmp/sun-check.ppm','wb')
out.write(f'P6\n{w} {h}\n255\n'.encode())
if bpp==16:
  buf=bytearray(w*h*3)
  j=0
  for i in range(0,len(raw),2):
    v=raw[i]|(raw[i+1]<<8)
    buf[j]=((v>>11)&0x1f)*255//31; buf[j+1]=((v>>5)&0x3f)*255//63; buf[j+2]=(v&0x1f)*255//31
    j+=3
  out.write(buf)
else:
  for i in range(0,len(raw),4):
    out.write(bytes((raw[i+2],raw[i+1],raw[i])))
out.close()
print('ok', bpp, 'bytes', w*h*3)
PY
pidof ivi-shell
date
