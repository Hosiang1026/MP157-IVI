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
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,101)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.12)
def swipe(x0,y0,x1,y1,steps=14,hold=0.018):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,102)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  time.sleep(0.03)
  for i in range(1,steps+1):
    t=i/steps
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t))
    ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t))
    ev(EV_SYN,0,0); time.sleep(hold)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.35)
def procs():
  out=[]
  for p in os.listdir('/proc'):
    if not p.isdigit(): continue
    try:
      cmd=open('/proc/%s/cmdline'%p,'rb').read().replace(b'\x00',b' ').decode('utf-8','ignore')
    except Exception:
      continue
    if './ivi-shell' not in cmd or 'bash' in cmd: continue
    st=open('/proc/%s/status'%p).read()
    state='?'; rss='?'
    for line in st.splitlines():
      if line.startswith('State:'): state=line.split()[1]
      if line.startswith('VmRSS:'): rss=line.split()[1]
    out.append((p,state,rss))
  return out
def dump(name):
  # RGB565 fb0 1024x600
  try:
    raw=open('/dev/fb0','rb').read(1024*600*2)
    open('/tmp/%s.rgb565'%name,'wb').write(raw)
    print('dump', name, len(raw))
  except Exception as e:
    print('dump_fail', name, e)
print('boot', procs())
# ensure home
tap(512,585); time.sleep(0.6)
tap(512,585); time.sleep(0.5)
dump('home0')
print('swipe L1 (to apps)')
swipe(860,320,160,320)
print(' after', procs()); dump('page1')
print('swipe L2')
swipe(860,320,160,320)
print(' after', procs()); dump('page2')
print('swipe R1 (back)')
swipe(160,320,860,320)
print(' after', procs()); dump('page1b')
print('swipe R2 (home)')
swipe(160,320,860,320)
print(' after', procs()); dump('home1')
print('swipe L3')
swipe(860,320,160,320)
print(' after', procs()); dump('page1c')
print('FINAL', procs())
fd.close()
PY
ls -l /tmp/home0.rgb565 /tmp/page1.rgb565 /tmp/home1.rgb565 2>/dev/null
'@
& ssh @ssh "root@$BOARD" $remote
# pull dumps
New-Item -ItemType Directory -Force -Path "d:\Github\MP157-IVI\out\swipe-test" | Out-Null
foreach ($n in @('home0','page1','page2','page1b','home1','page1c')) {
  & scp @ssh "root@${BOARD}:/tmp/$n.rgb565" "d:\Github\MP157-IVI\out\swipe-test\$n.rgb565" 2>$null
}
