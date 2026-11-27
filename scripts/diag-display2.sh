#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
echo ===other-gui===
ps aux 2>/dev/null | grep -iE 'weston|wayland|qt|demo|egl|fb' | grep -v grep
ps | grep -iE 'weston|wayland|demo|matrix|egl' | grep -v grep
echo ===env-pid===
pid=$(ps | awk '/ivi-shell/ && !/awk/ {print $1; exit}')
echo pid=$pid
if [ -n "$pid" ]; then
  tr '\0' '\n' </proc/$pid/environ | sort
  echo ===maps-gpu===
  grep -E 'GAL|EGL|GLES|fb|drm|viv' /proc/$pid/maps | head -40
  echo ===fd===
  ls -l /proc/$pid/fd | sed -n '1,60p'
fi
echo ===fb-blank===
cat /sys/class/graphics/fb0/blank
echo 0 >/sys/class/graphics/fb0/blank
echo 1 >/sys/class/backlight/panel-backlight/brightness
echo ===input===
ls -l /dev/input/
cat /proc/bus/input/devices 2>/dev/null | head -80
echo ===qt-qml===
ls /opt/ivi/qt/qml 2>/dev/null | head
ls /opt/ivi/*.qml /opt/ivi/qml 2>/dev/null
find /opt/ivi -name '*.qml' 2>/dev/null | head -30
ls -la /opt/ivi/ | head -40
REMOTE
