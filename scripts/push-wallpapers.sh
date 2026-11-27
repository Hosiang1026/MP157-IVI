#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ROOT=/mnt/d/Github/MP157-IVI
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
ok=0
for i in $(seq 1 10); do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ]
tar czf /tmp/walls.tgz -C "$ROOT/assets/wallpapers" .
"${SSH[@]}" "root@$BOARD" 'cat >/tmp/walls.tgz' < /tmp/walls.tgz
"${SSH[@]}" "root@$BOARD" 'mkdir -p /opt/ivi/wallpapers/builtin && cd /opt/ivi/wallpapers/builtin && gunzip -c /tmp/walls.tgz | tar xf - && ls -lh'
echo done
