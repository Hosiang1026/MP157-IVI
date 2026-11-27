#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ROOT=/mnt/d/Github/MP157-IVI
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
ok=0
for i in $(seq 1 12); do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ]

# push service files
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "$ROOT/deploy/ivi-shell.service" "root@$BOARD:/opt/ivi/ivi-shell.service" || true
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "$ROOT/scripts/run-ivi-shell.sh" "root@$BOARD:/opt/ivi/run-ivi-shell.sh" || true

"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
echo ===init===
ls -la /etc/init.d/ 2>/dev/null
ls -la /etc/rc*.d 2>/dev/null | head
command -v systemctl; systemctl --version 2>/dev/null | head -1
cat /etc/inittab 2>/dev/null
ls -la /usr/bin/mxapp2* /bin/mxapp2* 2>/dev/null
grep -RIn 'mxapp\|ivi-shell\|S99\|auto' /etc/init.d /etc/inittab /etc/rc.local /root 2>/dev/null | head -40
ps | grep -E 'mxapp|ivi-shell' | grep -v grep
REMOTE
