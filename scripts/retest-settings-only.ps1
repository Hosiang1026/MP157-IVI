$ErrorActionPreference = "Continue"
$BIND = "169.254.126.224"
$BOARD = "169.254.171.210"
$ssh = @(
  "-o", "BindAddress=$BIND",
  "-o", "StrictHostKeyChecking=no",
  "-o", "UserKnownHostsFile=/dev/null",
  "-o", "ConnectTimeout=15"
)
$remote = @'
set +e
systemctl stop ivi-shell 2>/dev/null
killall -9 mxapp2 mxapp ivi-shell 2>/dev/null
sleep 1
cd /opt/ivi
: >/tmp/ivi-shell.log
./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
disown
sleep 7
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,91)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.12)
def swipe(x0,y0,x1,y1,steps=10):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,92)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  for i in range(1,steps+1):
    t=i/steps
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0); time.sleep(0.015)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.25)
def procs():
  out=[]
  for p in os.listdir('/proc'):
    if not p.isdigit(): continue
    try:
      cmd=open('/proc/%s/cmdline'%p,'rb').read().replace(b'\x00',b' ').decode('utf-8','ignore')
    except Exception:
      continue
    if './ivi-shell' not in cmd: continue
    if 'bash' in cmd: continue
    st=open('/proc/%s/status'%p).read()
    state='?'; rss='?'
    for line in st.splitlines():
      if line.startswith('State:'): state=line.split()[1]
      if line.startswith('VmRSS:'): rss=line.split()[1]
    out.append((p,state,rss))
  return out
tap(512,585); time.sleep(0.5)
swipe(850,300,180,300); time.sleep(0.5)
# settings idx=1
print('boot', procs())
tap(316,131)
for i in range(10):
  time.sleep(0.5)
  print('t', 0.5*(i+1), procs())
  if not procs():
    print('DEAD')
    break
else:
  tap(512,585); time.sleep(1.5); print('home', procs())
fd.close()
PY
tail -n 30 /tmp/ivi-shell.log | grep -v TouchPoint
'@
& ssh @ssh "root@$BOARD" $remote
