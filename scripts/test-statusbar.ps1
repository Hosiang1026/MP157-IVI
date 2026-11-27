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
echo "===== OS counterparts ====="
date '+%F %T'
echo "--- wifi iface ---"
IFACE=${IVI_WIFI_IFACE:-wlan0}
[ -f /opt/ivi/board.env ] && . /opt/ivi/board.env 2>/dev/null
IFACE=${IVI_WIFI_IFACE:-wlan0}
ip link show "$IFACE" 2>/dev/null | head -3
iwconfig "$IFACE" 2>/dev/null | head -8
iw dev "$IFACE" link 2>/dev/null | head -10
echo "--- bluetooth ---"
hciconfig -a 2>/dev/null | head -12
bluetoothctl show 2>/dev/null | head -15
echo "--- volume ---"
amixer get Speake 2>/dev/null | head -8
amixer sget Master 2>/dev/null | head -6
echo "--- can ---"
ip link show can0 2>/dev/null | head -3
echo "--- gps ---"
ls -l /dev/tty*GPS* /dev/ttyUSB* /dev/ttyS* 2>/dev/null | head -10
echo "--- qt settings ---"
find /root /home /opt/ivi -name '*.conf' 2>/dev/null | head -20
ls /root/.config 2>/dev/null
ls /root/.config/*/ 2>/dev/null | head -30
# common Qt org
for d in /root/.config/Unknown\ Organization /root/.config/ivi /root/.config/MP157*; do
  [ -d "$d" ] && echo "DIR $d" && find "$d" -type f | head
done
find /root/.config -name '*.conf' 2>/dev/null | while read f; do
  echo "CONF $f"
  grep -E 'wifi|bluetooth|volume|battery|wifiName|wifiSignal' "$f" 2>/dev/null
done
echo "===== ensure home + dump status bar ====="
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,111)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.12)
tap(512,585); time.sleep(0.5)
tap(512,585); time.sleep(0.8)
# capture top 48 rows RGB565 1024x600
W,H,BAR=1024,600,48
raw=open('/dev/fb0','rb').read(W*H*2)
bar=raw[:W*BAR*2]
open('/tmp/statusbar.rgb565','wb').write(bar)
# crude clock digit presence: left region brightness variance
import array
px=array.array('H')
px.frombytes(bar)
def cell_var(x0,x1,y0,y1):
  s=0; s2=0; n=0
  for y in range(y0,y1):
    base=y*W
    for x in range(x0,x1):
      v=px[base+x]; n+=1; s+=v; s2+=v*v
  if n==0: return 0
  m=s/n; return (s2/n)-m*m
regions={
  'clock_left': (20,160,6,36),
  'weather_mid': (160,360,6,36),
  'hub_center': (420,620,6,36),
  'icons_right': (780,1000,6,36),
}
for name,(x0,x1,y0,y1) in regions.items():
  print('var', name, round(cell_var(x0,x1,y0,y1),1))
# mean luminance right icons strip slices
slices=[('wifi_zone',860,920),('bt_zone',920,960),('bat_zone',960,1010)]
for name,x0,x1 in slices:
  s=0;n=0
  for y in range(8,34):
    base=y*W
    for x in range(x0,x1):
      v=px[base+x]
      r=(v>>11)&31; g=(v>>5)&63; b=v&31
      s += r*8+g*4+b*8; n+=1
  print('lum', name, round(s/max(1,n),1))
print('alive', any('./ivi-shell' in open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore') for p in os.listdir('/proc') if p.isdigit()))
fd.close()
PY
echo "===== weather/gps related env ====="
grep -E 'IVI_|WEATHER|GPS' /opt/ivi/board.env 2>/dev/null
ps | grep ivi-shell | grep -v grep
'@
& ssh @ssh "root@$BOARD" $remote
New-Item -ItemType Directory -Force -Path "d:\Github\MP157-IVI\out\statusbar" | Out-Null
& scp @ssh "root@${BOARD}:/tmp/statusbar.rgb565" "d:\Github\MP157-IVI\out\statusbar\statusbar.rgb565"
