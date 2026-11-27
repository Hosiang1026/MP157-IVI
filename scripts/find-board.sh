#!/bin/bash
set -eu
echo "=== ifaces ==="
ip -4 addr show | awk '/^[0-9]+:/{n=$2} /inet /{print n,$2}'
echo "=== neigh ==="
ip neigh show | grep 169.254 || true
echo "=== ping/ssh ==="
for bind in 169.254.126.224 169.254.83.107; do
  for host in 169.254.171.210 169.254.126.210 169.254.83.210; do
    if ping -c1 -W1 -I "$bind" "$host" >/dev/null 2>&1; then
      echo "PING_OK bind=$bind host=$host"
    fi
    if ssh -o BindAddress="$bind" -o ConnectTimeout=2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o BatchMode=yes "root@$host" 'hostname; uname -m' 2>/dev/null; then
      echo "SSH_OK bind=$bind host=$host"
    fi
  done
done
# quick ARP sweep on eth0 link-local (common USB gadget)
IF=eth0
SIP=169.254.126.224
echo "=== arping sweep eth0 (sample) ==="
for last in 1 2 10 100 171 210 224; do
  tip=169.254.171.$last
  if command -v arping >/dev/null 2>&1; then
    arping -c1 -w1 -I "$IF" "$tip" 2>/dev/null | grep -q reply && echo "ARP $tip" || true
  else
    ping -c1 -W1 -I "$SIP" "$tip" >/dev/null 2>&1 && echo "PING $tip" || true
  fi
done
echo done
