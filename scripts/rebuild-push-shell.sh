#!/bin/bash
set -euo pipefail
ROOT=/mnt/d/Github/MP157-IVI
# shellcheck disable=SC1091
source /home/administrator/mp157-dev/env-mp157.sh
export QT_HOST_PATH=${QT_HOST_PATH:-/home/administrator/mp157-dev/qt-host/6.8.3/gcc_64}
export IVI_QT6_DIR=${IVI_QT6_DIR:-/home/administrator/mp157-dev/qt-arm/6.8.3}
export IVI_BUILD_DIR=${IVI_BUILD_DIR:-$ROOT/build-mp157}
export CMAKE_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE:-/home/administrator/mp157-dev/sdk/toolchain-armv7.cmake}
cd "$ROOT"
# incremental: avoid wiping cache if already configured with host path
if [ ! -f "$IVI_BUILD_DIR/CMakeCache.txt" ] || ! grep -q "QT_HOST_PATH:PATH=$QT_HOST_PATH" "$IVI_BUILD_DIR/CMakeCache.txt" 2>/dev/null; then
  rm -rf "$IVI_BUILD_DIR"
fi
sh scripts/build-mp157.sh
BIN="$IVI_BUILD_DIR/src/shell/ivi-shell"
[ -x "$BIN" ] || BIN="$IVI_BUILD_DIR/ivi-shell"
ls -lh "$BIN"

BOARD=${IVI_BOARD_HOST:-192.168.2.100}
BIND=${IVI_SSH_BIND:-}
SSH_BASE=(ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
SCP_BASE=(scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=30)
if [ -n "$BIND" ]; then
  SSH_BASE+=(-o "BindAddress=$BIND")
  SCP_BASE+=(-o "BindAddress=$BIND")
  ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
fi
SSH=("${SSH_BASE[@]}")
ok=0
for i in $(seq 1 10); do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ]

"${SSH[@]}" "root@$BOARD" 'killall -9 ivi-shell 2>/dev/null; sleep 1; true'
"${SCP_BASE[@]}" "$BIN" "root@$BOARD:/opt/ivi/ivi-shell"
"${SCP_BASE[@]}" "$ROOT/scripts/run-ivi-shell.sh" "root@$BOARD:/opt/ivi/run-ivi-shell.sh"

"${SCP_BASE[@]}" "$ROOT/board/mp157/board.env.example" "root@$BOARD:/opt/ivi/board.env" || true
"${SCP_BASE[@]}" "$ROOT/apps/settings/Main.qml" "root@$BOARD:/opt/ivi/apps/settings/Main.qml" || true
"${SCP_BASE[@]}" "$ROOT/apps/map/Main.qml" "root@$BOARD:/opt/ivi/apps/map/Main.qml" || true
"${SCP_BASE[@]}" "$ROOT/apps/carplay/Main.qml" "root@$BOARD:/opt/ivi/apps/carplay/Main.qml" || true
"${SCP_BASE[@]}" "$ROOT/apps/radio/Main.qml" "root@$BOARD:/opt/ivi/apps/radio/Main.qml" || true
"${SCP_BASE[@]}" "$ROOT/apps/weather/WeatherIcon.qml" "root@$BOARD:/opt/ivi/apps/weather/WeatherIcon.qml" || true
"${SCP_BASE[@]}" "$ROOT/apps/weather/Main.qml" "root@$BOARD:/opt/ivi/apps/weather/Main.qml" || true
"${SCP_BASE[@]}" "$ROOT/apps/dashcam/Main.qml" "root@$BOARD:/opt/ivi/apps/dashcam/Main.qml" || true
"${SCP_BASE[@]}" "$ROOT/apps/files/Main.qml" "root@$BOARD:/opt/ivi/apps/files/Main.qml" || true
if [ -d "$ROOT/assets/maps" ]; then
  "${SSH[@]}" "root@$BOARD" 'mkdir -p /opt/ivi/maps'
  "${SCP_BASE[@]}" -r "$ROOT/assets/maps/." "root@$BOARD:/opt/ivi/maps/" || true
fi
if [ -d "$ROOT/assets/wallpapers" ]; then
  "${SCP_BASE[@]}" -r "$ROOT/assets/wallpapers/." "root@$BOARD:/opt/ivi/wallpapers/builtin/" || true
fi

"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
chmod 755 /opt/ivi/ivi-shell /opt/ivi/run-ivi-shell.sh
# reap zombies / free gpu
killall -9 mxapp2 mxapp ivi-shell 2>/dev/null
sleep 1
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null
cd /opt/ivi
nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 5
ps | grep ivi-shell | grep -v grep
pid=$(ps | awk '/\.\/ivi-shell/ && !/awk/ {print $1; exit}')
echo pid=$pid
if [ -n "$pid" ]; then
  cat /proc/$pid/status | grep -E 'State|VmRSS'
fi
grep -vE 'TouchPoint|reporting Touch' /tmp/ivi-shell.log | head -n 40
# quick open settings then home
python3 - <<'PY'
import struct,time,os
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,31)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def swipe(x0,y0,x1,y1,steps=10):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,32)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  for i in range(1,steps+1):
    t=i/steps; ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0); time.sleep(0.02)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def alive():
  for p in os.listdir('/proc'):
    if not p.isdigit(): continue
    try: cmd=open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore')
    except: continue
    if 'ivi-shell' in cmd:
      st=open('/proc/%s/status'%p).read()
      return 'Z' if 'State:\tZ' in st else 'OK'
  return 'DEAD'
time.sleep(1)
tap(512,585); time.sleep(0.3)
swipe(850,300,180,300); time.sleep(0.5)
tap(118,303); time.sleep(2.5)
print('settings', alive())
tap(512,585); time.sleep(0.5)
print('home', alive())
fd.close()
PY
REMOTE
