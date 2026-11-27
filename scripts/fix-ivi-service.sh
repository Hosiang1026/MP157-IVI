#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ROOT=/mnt/d/Github/MP157-IVI
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "$ROOT/deploy/ivi-shell.service" "root@$BOARD:/etc/systemd/system/ivi-shell.service"
"${SSH[@]}" "root@$BOARD" 'systemctl daemon-reload; systemctl enable ivi-shell.service; systemctl restart ivi-shell.service; sleep 3; systemctl is-enabled ivi-shell.service; systemctl is-active ivi-shell.service; ps | grep "[i]vi-shell"'
