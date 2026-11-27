#!/bin/bash
set -eu
IF=eth0
BIND=169.254.126.224
echo "scanning $IF from $BIND ..."
# parallel ping chunks of 169.254.0-255 last octet on .171 and .126 and .0
found=0
for net in 171 126 0 1 83; do
  for i in $(seq 1 254); do
    (
      tip=169.254.$net.$i
      if [ "$tip" = "$BIND" ]; then exit 0; fi
      if ping -c1 -W1 -I "$BIND" "$tip" >/dev/null 2>&1; then
        echo "HIT $tip"
        ssh -o BindAddress="$BIND" -o ConnectTimeout=2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
          "root@$tip" 'echo SSH_OK; hostname; cat /etc/hostname 2>/dev/null; uname -a' 2>/dev/null || echo "ping_only $tip"
      fi
    ) &
    # limit parallelism
    if (( i % 40 == 0 )); then wait; fi
  done
  wait
done
echo scan_done
