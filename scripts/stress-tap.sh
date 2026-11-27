#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,9)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.2)
def swipe(x0,y0,x1,y1,steps=10):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,10)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  for i in range(1,steps+1):
    t=i/steps
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0)
    time.sleep(0.02)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.3)

def alive():
  for p in os.listdir('/proc'):
    if not p.isdigit(): continue
    try:
      cmd=open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore')
    except Exception:
      continue
    if 'ivi-shell' in cmd:
      st=open('/proc/%s/status'%p).read()
      if 'State:\tZ' in st: return 'ZOMBIE'
      return 'OK:'+p
  return 'DEAD'

print('before', alive())
# dock taps
for x in (250,400,512,650,780):
  tap(x, 520)
  time.sleep(0.6)
  tap(512, 585)  # home
  time.sleep(0.4)
  print('after dock', x, alive())
# swipe apps page and tap grid
swipe(850,300,180,300)
time.sleep(0.5)
for i,x in enumerate([120,300,480,660,840,120,300,480,660,840,120,300]):
  y=180 if i<5 else (320 if i<10 else 460)
  tap(x,y)
  time.sleep(0.7)
  tap(512,585)
  time.sleep(0.35)
  a=alive()
  print('after grid', i, a)
  if a.startswith('Z') or a=='DEAD':
    break
print('final', alive())
fd.close()
PY
ps | grep ivi-shell | grep -v grep
pid=$(ps | awk '/\.\/ivi-shell/ && !/awk/ {print $1; exit}')
[ -n "$pid" ] && cat /proc/$pid/status | grep -E 'State|VmRSS'
dmesg | tail -n 15
REMOTE
