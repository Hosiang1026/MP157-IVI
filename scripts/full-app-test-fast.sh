#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
OUT=/mnt/d/Github/MP157-IVI/tmp-app-test
mkdir -p "$OUT"
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
ok=0
for i in $(seq 1 10); do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ] || exit 1

# kill leftover
"${SSH[@]}" "root@$BOARD" 'killall -9 python3 2>/dev/null; mkdir -p /tmp/apptest; rm -f /tmp/apptest/*; systemctl restart ivi-shell; sleep 5; ps | grep "[.]/ivi-shell"'

# push and run fast tester (raw fb dump only)
"${SSH[@]}" "root@$BOARD" 'cat >/tmp/app_test.py' < /mnt/d/Github/MP157-IVI/scripts/board_app_test.py
"${SSH[@]}" "root@$BOARD" 'python3 /tmp/app_test.py' | tee "$OUT/report.txt"

# pull raw frames
mkdir -p "$OUT/raw"
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "root@$BOARD:/tmp/apptest/*.raw" "$OUT/raw/" || true
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "root@$BOARD:/tmp/apptest/report.txt" "$OUT/report-board.txt" || true

python3 /mnt/d/Github/MP157-IVI/scripts/rawfb_to_png.py "$OUT/raw" "$OUT/png"
echo '===REPORT==='
cat "$OUT/report.txt"
