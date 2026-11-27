#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20)
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
echo ===find-mxapp===
which mxapp2 mxapp 2>/dev/null
ls -l /usr/bin/mxapp* 2>/dev/null
grep -RIn 'mxapp' /etc 2>/dev/null | head -50
grep -RIn 'mxapp' /usr/bin /usr/sbin /opt 2>/dev/null | head -30
ls /etc/init.d/ 2>/dev/null
cat /etc/inittab 2>/dev/null
cat /etc/rc.local 2>/dev/null
# disable common start scripts
for f in /etc/init.d/S99* /etc/init.d/*mx* /etc/init.d/*app* /etc/init.d/*qt*; do
  [ -e "$f" ] || continue
  echo INIT:$f
  head -n 40 "$f"
done
# sample framebuffer non-zero pixels
python3 - <<'PY' 2>/dev/null || busybox dd if=/dev/fb0 bs=1024 count=1 2>/dev/null | wc -c
import os,struct
fb=open('/dev/fb0','rb')
data=fb.read(1024*600*4)
fb.close()
nonzero=sum(1 for i in range(0,len(data),4) if data[i:i+4]!=b'\x00\x00\x00\x00')
print('fb_bytes',len(data),'nonzero_pixels',nonzero)
# sample some colors
from collections import Counte
c=Counter(data[i:i+4] for i in range(0,min(len(data),1024*200*4),4))
print('top',c.most_common(5))
PY
echo ===ivi===
ps | grep ivi-shell | grep -v grep
# strip noisy touch logs, show warnings/errors
grep -vE 'TouchPoint|reporting Touch|evdevtouch: Using|Updating QInput' /tmp/ivi-shell.log | tail -n 80
REMOTE
