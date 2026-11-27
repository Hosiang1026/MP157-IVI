#!/bin/sh
set +e
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
W,H=1024,600
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,521)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.04); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def swipe(x0,y0,x1,y1,steps=10,delay=0.016):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,522)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  for i in range(1,steps+1):
    t=i/steps
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t))
    ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0); time.sleep(delay)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def dump(path):
  open(path,'wb').write(open('/dev/fb0','rb').read(W*H*2))
  print('wrote', path)
tap(512,585); time.sleep(0.5)
tap(512,585); time.sleep(0.6)
swipe(820,300,180,300,steps=14,delay=0.015)
time.sleep(0.8)
dump('/tmp/home-page1.rgb565')
for k in range(5):
  swipe(640,290,500,290,steps=7,delay=0.018)
  time.sleep(0.12)
  dump('/tmp/home-mid%d.rgb565'%k)
  time.sleep(0.2)
  swipe(420,290,560,290,steps=7,delay=0.018)
  time.sleep(0.4)
time.sleep(0.5)
dump('/tmp/home-after-light.rgb565')
print('alive', any('./ivi-shell' in open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore') for p in os.listdir('/proc') if p.isdigit()))
fd.close()
PY
