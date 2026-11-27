#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
echo ===ps===
ps | grep -E 'ivi|qt' | grep -v grep
echo ===log===
tail -n 150 /tmp/ivi-shell.log 2>/dev/null
echo ===log2===
ls -la /opt/ivi/logs 2>/dev/null
tail -n 80 /opt/ivi/logs/* 2>/dev/null
echo ===fb===
ls -l /dev/fb* /dev/dri/* 2>/dev/null
cat /sys/class/graphics/fb0/virtual_size 2>/dev/null
cat /sys/class/graphics/fb0/name 2>/dev/null
cat /sys/class/graphics/fb0/blank 2>/dev/null
echo ===bl===
ls /sys/class/backlight/ 2>/dev/null
for d in /sys/class/backlight/*; do
  echo "$d"
  cat "$d/brightness" "$d/max_brightness" "$d/bl_power" 2>/dev/null
done
echo ===gpu===
ls -l /usr/lib/libGAL* /usr/lib/libEGL* /usr/lib/libGLESv2* /usr/lib/libOpenVG* 2>/dev/null
ls /opt/ivi/qt/plugins/platforms/ 2>/dev/null
echo ===env===
cat /opt/ivi/board.env 2>/dev/null
echo ===dmesg===
dmesg 2>/dev/null | grep -iE 'gal|gpu|fb|drm|viv|etnaviv' | tail -n 40
echo ===lsof-fb===
ls -l /proc/*/fd 2>/dev/null | head -1
for p in $(pgrep -x ivi-shell); do
  echo pid=$p
  ls -l /proc/$p/fd 2>/dev/null | head -40
  tr '\0' '\n' </proc/$p/environ 2>/dev/null | grep -E 'QT_|LD_|IVI_' || true
done
REMOTE
