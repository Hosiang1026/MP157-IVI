#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
echo "===== WSL ifaces ====="
ip -4 addr show eth0
ip link show eth0
echo "===== route ====="
ip route | grep -E '169.254|default' || true
echo "===== neigh eth0 ====="
ip neigh show dev eth0 || true
echo "===== ping board from WSL ====="
ping -c3 -W2 -I "$BIND" "$BOARD" || true
echo "===== ping self ====="
ping -c1 -W1 "$BIND" || true
echo "===== ssh try ====="
ssh -vvv -o BindAddress="$BIND" -o ConnectTimeout=5 -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null -o BatchMode=yes "root@$BOARD" 'echo ok' 2>&1 | tail -40
echo "===== sweep ping .171.1-254 (hits only) ====="
for i in $(seq 1 254); do
  tip=169.254.171.$i
  [ "$tip" = "$BIND" ] && continue
  if ping -c1 -W1 -I "$BIND" "$tip" >/dev/null 2>&1; then
    echo "HIT $tip"
  fi
done &
PID=$!
sleep 90
kill $PID 2>/dev/null || true
wait $PID 2>/dev/null || true
echo "===== neigh after sweep ====="
ip neigh show dev eth0 | grep -v FAILED || true
echo done
