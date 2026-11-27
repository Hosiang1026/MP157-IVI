#!/bin/bash
set -euo pipefail
ROOT=/mnt/d/Github/MP157-IVI
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
ok=0
for i in $(seq 1 12); do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ]
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "$ROOT/apps/settings/Main.qml" "root@$BOARD:/opt/ivi/apps/settings/Main.qml"
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
killall -9 ivi-shell 2>/dev/null
sleep 1
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null
cd /opt/ivi
nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 5
ps | grep ivi-shell | grep -v grep
# open settings via touch: home -> swipe -> find purple settings; also try dock
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,13)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def swipe(x0,y0,x1,y1,steps=12):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,14)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  for i in range(1,steps+1):
    t=i/steps
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0)
    time.sleep(0.02)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def state():
  for p in os.listdir('/proc'):
    if not p.isdigit(): continue
    try: cmd=open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore')
    except: continue
    if 'ivi-shell' in cmd:
      st=open('/proc/%s/status'%p).read()
      if 'State:\tZ' in st: return 'ZOMBIE'
      rss=[l for l in st.splitlines() if l.startswith('VmRSS')][0]
      return 'OK '+rss
  return 'DEAD'
print('before', state())
time.sleep(1)
# dock settings often near right
tap(512,585); time.sleep(0.3)
tap(700,520); time.sleep(2.5)
print('after dock', state())
# apps page: settings order~5 index, slot
swipe(850,300,180,300); time.sleep(0.6)
# try settings positions
for x,y in [(840,180),(660,180),(480,320),(300,180)]:
  tap(x,y); time.sleep(2.0)
  s=state(); print('tap',x,y,s)
  if s.startswith('OK'):
    # dump fb sample uniqueness as proxy for settings UI (lighter glass)
    break
  tap(512,585); time.sleep(0.4)
print('final', state())
fd.close()
PY
REMOTE
