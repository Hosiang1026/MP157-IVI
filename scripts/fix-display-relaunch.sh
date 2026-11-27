#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
echo ===before===
ps | grep -E 'mxapp|ivi-shell|weston' | grep -v grep
# stop factory UI
killall -9 mxapp2 2>/dev/null
killall -9 mxapp 2>/dev/null
killall -9 ivi-shell 2>/dev/null
sleep 1
# disable autostart if present
for f in /etc/init.d/S*mxapp* /etc/init.d/*mxapp* /etc/rc.local /etc/xdg/autostart/* /usr/bin/start-mxapp* /etc/profile.d/*mx*; do
  [ -e "$f" ] || continue
  echo found:$f
done
ls /etc/init.d/ 2>/dev/null | grep -iE 'mx|qt|app|gui|weston' || true
# unblank + backlight
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null
echo 1 >/sys/class/backlight/panel-backlight/brightness 2>/dev/null
# font dir empty warning fix: create placeholder + use system fonts if any
mkdir -p /opt/ivi/qt/lib/fonts
if [ -d /usr/share/fonts ]; then
  find /usr/share/fonts -type f \( -name '*.ttf' -o -name '*.otf' \) 2>/dev/null | head -5 | while read f; do
    cp -n "$f" /opt/ivi/qt/lib/fonts/ 2>/dev/null || true
  done
fi
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
cd /opt/ivi
export QT_QPA_PLATFORM=eglfs
export QT_QPA_EGLFS_INTEGRATION=eglfs_viv
export QT_LOGGING_RULES='qt.qpa.*=true'
nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 5
echo ===after-ps===
ps | grep -E 'mxapp|ivi-shell' | grep -v grep
echo ===log===
cat /tmp/ivi-shell.log
echo ===autostart===
grep -RIn 'mxapp' /etc/init.d /etc/inittab /etc/rc* /root /usr/bin 2>/dev/null | head -40
REMOTE
