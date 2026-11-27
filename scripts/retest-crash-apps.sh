#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
for app in radio files map carplay; do
  echo "===== $app ====="
  systemctl restart ivi-shell
  sleep 5
  dmesg -c >/dev/null 2>&1
  : >/tmp/ivi-shell.log
  python3 - <<PY
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,71)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.15)
def swipe(x0,y0,x1,y1,steps=10):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,72)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  for i in range(1,steps+1):
    t=i/steps
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0); time.sleep(0.015)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.3)
def alive():
  for p in os.listdir('/proc'):
    if not p.isdigit(): continue
    try: cmd=open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore')
    except: continue
    if 'ivi-shell' in cmd:
      st=open('/proc/%s/status'%p).read()
      return 'Z' if 'State:\tZ' in st else 'OK'
  return 'DEAD'
idx={'radio':2,'files':4,'map':7,'carplay':10}['$app']
cols,gapX,gapY,left,top=5,24,18,32,48
W,H,gridReserve=960,540,40
slotW=(W-(cols-1)*gapX)//cols
slotH=(H-gridReserve-2*gapY)//3
gridW=cols*slotW+(cols-1)*gapX
gridH=3*slotH+2*gapY
gridTop=max(6,(H-gridReserve-gridH)//2)
ox=(W-gridW)/2
col,row=idx%cols,idx//cols
x=left+ox+col*(slotW+gapX)+slotW/2
y=top+gridTop+row*(slotH+gapY)+slotH/2
tap(512,585); time.sleep(0.3)
swipe(850,300,180,300); time.sleep(0.5)
print('before', alive(), 'tap', x,y)
tap(x,y)
for i in range(8):
  time.sleep(0.5)
  a=alive()
  print('t=%.1f %s'%(0.5*(i+1), a))
  if a!='OK':
    break
# light interact only for files
if '$app'=='files' and alive()=='OK':
  tap(180,180); time.sleep(1); print('after sidebar', alive())
  tap(800,120); time.sleep(1); print('after refresh', alive())
fd.close()
PY
  echo '---log---'
  tail -n 40 /tmp/ivi-shell.log 2>/dev/null
  echo '---dmesg---'
  dmesg | tail -n 15
done
REMOTE
