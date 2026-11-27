#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
ok=0
for i in $(seq 1 12); do
  if "${SSH[@]}" root@$BOARD "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ] || exit 1
"${SSH[@]}" root@$BOARD bash -s <<'REMOTE'
set +e
echo ===ps===
ps | grep ivi | grep -v grep
echo ===walls===
ls -la /opt/ivi/wallpapers/builtin 2>/dev/null | head
find /opt/ivi/wallpapers -type f 2>/dev/null | head -40
echo ===settings===
ls -la /opt/ivi/apps/settings/
# tap settings-ish and watch
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,11)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def swipe(x0,y0,x1,y1,steps=12):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,12)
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
      rss=[l for l in st.splitlines() if l.startswith('VmRSS')][0]
      s=[l for l in st.splitlines() if l.startswith('State')][0]
      return s+' '+rss+' pid='+p
  return 'DEAD'

open('/tmp/ivi-shell.log','a').write('\n===OPEN_SETTINGS===\n')
print('before', state())
# home then dock settings (often 4th icon) and also page1 settings
tap(512,585); time.sleep(0.4)
# try purple settings on dock ~650,520
tap(650,520)
time.sleep(2.5)
print('after dock tap', state())
# if still home, swipe and tap settings grid - settings often mid
swipe(850,300,180,300); time.sleep(0.5)
# try several purple-ish slots
for x,y in [(660,180),(480,180),(840,180),(300,320),(660,320)]:
  print('tap',x,y, state())
  tap(x,y); time.sleep(2.0)
  s=state(); print(' ->', s)
  if 'Z' in s or s=='DEAD':
    break
  tap(512,585); time.sleep(0.5)
print('final', state())
print('---log---')
print(open('/tmp/ivi-shell.log','r',errors='ignore').read().split('===OPEN_SETTINGS===')[-1][-2000:])
fd.close()
PY
dmesg | tail -n 20
REMOTE
