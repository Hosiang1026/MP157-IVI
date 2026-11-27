#!/bin/bash
set -u
sed -i 's/\r$//' /mnt/d/Github/MP157-IVI/scripts/stress-tap.sh
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
for i in $(seq 1 15); do
  echo try$i
  if ssh -o BindAddress=169.254.126.224 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 \
      root@169.254.171.210 "echo up"; then
    exec bash /mnt/d/Github/MP157-IVI/scripts/stress-tap.sh
  fi
  sleep 4
done
exit 1
