#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ROOT=/mnt/d/Github/MP157-IVI
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20)
SCP=(scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)

mkdir -p /tmp/ivi-fonts
cp -f /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf /usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf /tmp/ivi-fonts/
cp -f /mnt/c/Windows/Fonts/msyh.ttc /mnt/c/Windows/Fonts/simhei.ttf /tmp/ivi-fonts/
sed -i 's/\r$//' "$ROOT/scripts/run-ivi-shell.sh"
"${SCP[@]}" -r /tmp/ivi-fonts/. "root@$BOARD:/tmp/ivi-fonts/"
"${SCP[@]}" "$ROOT/scripts/run-ivi-shell.sh" "root@$BOARD:/opt/ivi/run-ivi-shell.sh"

"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
mkdir -p /opt/ivi/qt/lib/fonts
cp -f /tmp/ivi-fonts/* /opt/ivi/qt/lib/fonts/
chmod 755 /opt/ivi/run-ivi-shell.sh
# prevent factory UI from reclaiming display
if [ -x /usr/bin/mxapp2 ] && [ ! -e /usr/bin/mxapp2.disabled ]; then
  mv /usr/bin/mxapp2 /usr/bin/mxapp2.disabled
fi
if [ -x /bin/mxapp2 ] && [ ! -e /bin/mxapp2.disabled ]; then
  mv /bin/mxapp2 /bin/mxapp2.disabled 2>/dev/null || true
fi
killall -9 mxapp2 mxapp ivi-shell 2>/dev/null
sleep 1
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null
echo 1 >/sys/class/backlight/panel-backlight/brightness 2>/dev/null
cd /opt/ivi
nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 6
ps | grep -E 'ivi-shell|mxapp' | grep -v grep
ls -la /opt/ivi/qt/lib/fonts/
grep -vE 'TouchPoint|reporting Touch' /tmp/ivi-shell.log | head -n 40
REMOTE
