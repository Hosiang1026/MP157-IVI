#!/bin/sh
set +e
python3 - <<'PY'
import struct,time,os,array
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
W,H=1024,600
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,501)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.04); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def swipe(x0,y0,x1,y1,steps=8,delay=0.018):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,502)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  for i in range(1,steps+1):
    t=i/steps
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t))
    ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0); time.sleep(delay)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
# home
tap(512,585); time.sleep(0.6)
tap(512,585); time.sleep(0.8)
# several light horizontal swipes (short, not full page)
for k in range(6):
  swipe(620,300,480,300,steps=6,delay=0.02)  # ~140px
  time.sleep(0.35)
  swipe(420,300,560,300,steps=6,delay=0.02)
  time.sleep(0.35)
time.sleep(0.5)
raw=open('/dev/fb0','rb').read(W*H*2)
open('/tmp/home-light-swipe.rgb565','wb').write(raw)
# analyze icon column variance in mid band (where icons sit)
px=array.array('H'); px.frombytes(raw)
def row_activity(y0,y1,x0=80,x1=940):
  act=[]
  for y in range(y0,y1):
    s=0
    base=y*W
    for x in range(x0,x1):
      v=px[base+x]
      r=(v>>11)&31; g=(v>>5)&63; b=v&31
      # non-wallpaper-ish: high saturation-ish / bright icon tiles
      s += abs(r*8-g*4)+abs(g*4-b*8)
    act.append(s)
  return act
act=row_activity(60,520)
# find peaks (icon rows) by local maxima of smoothed activity
sm=[sum(act[max(0,i-2):i+3])/5 for i in range(len(act))]
peaks=[]
for i in range(5,len(sm)-5):
  if sm[i]>sm[i-1] and sm[i]>=sm[i+1] and sm[i]> (sum(sm)/len(sm))*1.15:
    if not peaks or i-peaks[-1]>25:
      peaks.append(i)
print('peaks_y', [60+p for p in peaks[:8]], 'count', len(peaks))
if len(peaks)>=2:
  gaps=[peaks[i+1]-peaks[i] for i in range(len(peaks)-1)]
  print('gaps', gaps)
  print('min_gap', min(gaps) if gaps else None)
alive=any('./ivi-shell' in open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore') for p in os.listdir('/proc') if p.isdigit())
print('alive', alive)
fd.close()
PY
