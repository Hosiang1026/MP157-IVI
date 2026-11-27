#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
OUT=/mnt/d/Github/MP157-IVI/tmp-app-test
mkdir -p "$OUT/raw2" "$OUT/png2"
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
"${SSH[@]}" "root@$BOARD" 'cat >/tmp/cap_apps.py' < /mnt/d/Github/MP157-IVI/scripts/board_capture_apps.py
"${SSH[@]}" "root@$BOARD" 'python3 /tmp/cap_apps.py'
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "root@$BOARD:/tmp/apptest2/*.raw" "$OUT/raw2/"
python3 /mnt/d/Github/MP157-IVI/scripts/rawfb_to_png.py "$OUT/raw2" "$OUT/png2"
ls "$OUT/png2"
