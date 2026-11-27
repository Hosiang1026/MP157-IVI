#!/bin/sh
set +e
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

find_core() {
python3 - <<'PY'
import math, time
w,h=1024,600
bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
d=time.localtime()
mins=d.tm_hour*60+d.tm_min+d.tm_sec/60.0
if 6*60 <= mins < 18*60:
    frac=max(0,min(1,(mins-360)/720))
    mode='sun'
else:
    if mins>=1080: nm=mins-1080
    else: nm=mins+360
    frac=max(0,min(1,nm/720))
    mode='moon'
ex=int(w*(0.08+frac*0.84 if mode=='sun' else 0.10+frac*0.80))
ey=int(h*(0.36-math.sin(frac*math.pi)*0.26 if mode=='sun' else 0.34-math.sin(frac*math.pi)*0.24))
best=(-1,-1,-1)
for y in range(max(8,ey-90), min(h-8,ey+90), 2):
  for x in range(max(8,ex-120), min(w-8,ex+120), 2):
    if bpp==16:
      i=(y*w+x)*2; v=raw[i]|(raw[i+1]<<8)
      r=((v>>11)&0x1f)*255//31; g=((v>>5)&0x3f)*255//63; b=(v&0x1f)*255//31
    else:
      i=(y*w+x)*4; r,g,b=raw[i+2],raw[i+1],raw[i]
    # prefer near-white / warm core
    score=r+g+b
    if mode=='sun' and r>200 and g>190 and b>160 and score>best[2]:
      best=(x,y,score)
    if mode=='moon' and r>180 and g>185 and b>190 and score>best[2]:
      best=(x,y,score)
print('clock', time.strftime('%H:%M:%S'), 'mode', mode, 'frac', round(frac,3))
print('expect', ex, ey, 'found', best[0], best[1], 'score', best[2])
if best[0]>=0:
  dx=abs(best[0]-ex); dy=abs(best[1]-ey)
  print('delta', dx, dy, 'PASS' if dx<90 and dy<90 else 'FAR')
else:
  print('delta - - MISS')
PY
}

ensure_ivi() {
  pid=$(pidof ivi-shell 2>/dev/null | awk '{print $1}')
  if [ -z "$pid" ]; then
    cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
    sleep 6
  fi
}

tap_home() {
python3 - <<'PY'
import struct,time
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,55)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
tap(512,585); time.sleep(0.6); tap(512,585)
fd.close()
PY
}

# preserve real time
REAL=$(date +%s)

run_case() {
  label="$1"; when="$2"; preview="$3"
  echo "=== $label $when preview=$preview ==="
  date -s "$when" >/dev/null
  echo "$preview" >/tmp/ivi-wx-preview
  # bounce shell so QML day/night + clockTick refresh immediately
  killall -9 ivi-shell 2>/dev/null
  sleep 1
  cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
  sleep 7
  tap_home
  sleep 1.2
  find_core
}

run_case morning "2026-11-26 07:00:00" clear
run_case noon "2026-11-26 12:00:00" clear
run_case evening "2026-11-26 17:00:00" clear
run_case night "2026-11-26 22:00:00" night
run_case predawn "2026-11-26 03:00:00" night

date -u -s "@$REAL" >/dev/null 2>&1 || date -s "@$REAL" >/dev/null 2>&1
# restore asia local roughly via existing timezone
echo clear >/tmp/ivi-wx-preview
killall -9 ivi-shell 2>/dev/null
sleep 1
cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 4
echo "restored $(date)"
ps | grep '[.]/ivi-shell' | grep -v grep
