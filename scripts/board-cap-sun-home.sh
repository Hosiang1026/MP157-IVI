#!/bin/sh
set +e
pid=$(pidof ivi-shell 2>/dev/null | awk '{print $1}')
if [ -z "$pid" ]; then
  cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
  i=0
  while [ $i -lt 20 ]; do
    pid=$(pidof ivi-shell 2>/dev/null | awk '{print $1}')
    [ -n "$pid" ] && break
    i=$((i + 1))
    sleep 1
  done
fi
echo "pid=$pid"
# wait past boot splash
sleep 8
python3 - <<'PY'
from pathlib import Path
p = Path('/root/.config/MP157/ivi-shell.conf')
raw = p.read_text() if p.exists() else ''
lines = [l for l in raw.splitlines()
         if not l.startswith('weatherFxEnabled=') and not l.startswith('lockTimeout=')]
out = []
inserted = False
for l in lines:
    out.append(l)
    if l.strip() == '[General]' and not inserted:
        out.append('weatherFxEnabled=true')
        out.append('lockTimeout=0')
        inserted = True
if not any(x.strip() == '[General]' for x in out):
    out = ['[General]', 'weatherFxEnabled=true', 'lockTimeout=0'] + out
elif not inserted:
    for i, l in enumerate(out):
        if l.strip() == '[General]':
            out.insert(i + 1, 'weatherFxEnabled=true')
            out.insert(i + 2, 'lockTimeout=0')
            break
p.write_text('\n'.join(out) + '\n')
print('conf ok')
PY
echo clear >/tmp/ivi-wx-preview
# tap home dock center to dismiss apps / ensure home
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
tap(512,585)
time.sleep(0.8)
tap(512,585)
time.sleep(1.0)
fd.close()
print('tapped home')
PY
sleep 1
python3 - <<'PY'
w,h=1024,600
bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
out=open('/tmp/sun-check.ppm','wb')
out.write(f'P6\n{w} {h}\n255\n'.encode())
bright=0
if bpp==16:
  for i in range(0,len(raw),2):
    v=raw[i]|(raw[i+1]<<8)
    r=((v>>11)&0x1f)*255//31
    g=((v>>5)&0x3f)*255//63
    b=(v&0x1f)*255//31
    out.write(bytes((r,g,b)))
    if r+g+b>40: bright+=1
else:
  for i in range(0,len(raw),4):
    out.write(bytes((raw[i+2],raw[i+1],raw[i])))
out.close()
print('bpp',bpp,'bright_px',bright)
cx,cy=798,72
img=open('/tmp/sun-check.ppm','rb').read()
j=nl=0
while nl<3:
  if img[j]==10: nl+=1
  j+=1
for r in (0,11,17,28,48,75,110):
  x=min(w-1,cx+r); y=cy
  o=j+(y*w+x)*3
  print('r=%d %d %d %d'%(r,img[o],img[o+1],img[o+2]))
print('cap ok')
PY
ps | grep '[.]/ivi-shell' | grep -v grep || true
