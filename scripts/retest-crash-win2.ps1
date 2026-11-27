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
killall -9 mxapp2 mxapp ivi-shell run-ivi-shell.sh 2>/dev/null
sleep 1
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null
cd /opt/ivi
: >/tmp/ivi-shell.log
./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
disown
sleep 7
python3 - <<'PY'
import struct,time,os,glob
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
    if './ivi-shell' not in cmd and not cmd.strip().endswith('ivi-shell'): continue
    if 'bash' in cmd: continue
    st=open('/proc/%s/status'%p).read()
    state='?'
    rss='?'
    for line in st.splitlines():
      if line.startswith('State:'): state=line.split()[1]
      if line.startswith('VmRSS:'): rss=line.split()[1]
    out.append((p,state,rss,cmd.strip()[:80]))
  return out
def ok():
  ps=procs()
  return len(ps)>0 and any(s in ('R','S','D') for _,s,_,_ in ps)
def app_xy(idx):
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
  return x,y
apps=[('radio',2),('files',4),('map',7),('carplay',10),('settings',1),('music',3),('weather',0),('video',5)]
print('boot', procs())
tap(512,585); time.sleep(0.5)
swipe(850,300,180,300); time.sleep(0.6)
for name,idx in apps:
  x,y=app_xy(idx)
  print('OPEN', name, int(x), int(y))
  tap(x,y)
  time.sleep(4.0)
  print('  open', procs())
  if not ok():
    print('CRASH_ON', name)
    break
  tap(512,585)
  time.sleep(2.2)
  print('  home', procs())
  if not ok():
    print('CRASH_ON_HOME', name)
    break
  if idx>=5:
    swipe(850,300,180,300); time.sleep(0.4)
print('FINAL', procs())
fd.close()
PY
echo '---log---'
grep -vE 'TouchPoint|reporting Touch' /tmp/ivi-shell.log | tail -n 50
echo '---dmesg---'
dmesg | tail -n 20
'@

& ssh @ssh "root@$BOARD" $remote
