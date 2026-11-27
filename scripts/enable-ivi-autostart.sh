#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ROOT=/mnt/d/Github/MP157-IVI
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
ok=0
for i in $(seq 1 10); do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ]

scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "$ROOT/deploy/ivi-shell.service" "$ROOT/deploy/ivi-early-splash.service" \
  "$ROOT/deploy/ivi-early-splash.sh" "$ROOT/deploy/skoda-early.rgb565" \
  "$ROOT/scripts/run-ivi-shell.sh" "root@$BOARD:/opt/ivi/"
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "$ROOT/board/mp157/board.env.example" "root@$BOARD:/opt/ivi/board.env"

"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set -e
chmod 755 /opt/ivi/run-ivi-shell.sh /opt/ivi/ivi-shell /opt/ivi/ivi-early-splash.sh

# keep factory UI disabled
[ -x /usr/bin/mxapp2 ] && mv /usr/bin/mxapp2 /usr/bin/mxapp2.disabled || true
[ -x /bin/mxapp2 ] && mv /bin/mxapp2 /bin/mxapp2.disabled || true

# disable factory HMI / mxapp units
systemctl disable --now myir.service mxapp2.service mxapp.service weston.service 2>/dev/null || true
for u in $(systemctl list-unit-files --type=service --no-pager 2>/dev/null | awk '/myir|mxapp|weston|qtapp|launcher/ {print $1}'); do
  echo disable:$u
  systemctl disable --now "$u" 2>/dev/null || true
done
psplash-write QUIT 2>/dev/null || true

# early SKODA fb splash; suppress vendor psplash
cp /opt/ivi/ivi-early-splash.service /etc/systemd/system/ivi-early-splash.service
cp /opt/ivi/ivi-shell.service /etc/systemd/system/ivi-shell.service
systemctl daemon-reload
systemctl enable ivi-early-splash.service
systemctl mask psplash-start.service psplash-quit.service 2>/dev/null || true
systemctl enable ivi-shell.service
# replace current manual process with service
killall -9 ivi-shell 2>/dev/null || true
sleep 1
systemctl restart ivi-shell.service
sleep 4
systemctl is-enabled ivi-early-splash.service ivi-shell.service
systemctl is-active ivi-shell.service || true
systemctl status ivi-shell.service --no-pager -l | head -40
ps | grep ivi-shell | grep -v grep || true
REMOTE
