#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
ok=0
for i in 1 2 3 4 5 6 7 8; do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ] || exit 1
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
echo ===ps===
ps | grep -E 'ivi-shell|mxapp' | grep -v grep
pid=$(ps | awk '/ivi-shell/ && !/awk/ {print $1; exit}')
echo pid=$pid
if [ -n "$pid" ]; then
  echo ===stat===
  cat /proc/$pid/status | grep -E 'State|VmRSS|VmSize|Threads|voluntary|nonvoluntary'
  ls -l /proc/$pid/fd 2>/dev/null | wc -l
  echo ===wchan===
  cat /proc/$pid/wchan; echo
  cat /proc/$pid/stack 2>/dev/null | head -30
fi
echo ===mem===
free -m 2>/dev/null || cat /proc/meminfo | head -8
echo ===log-tail===
tail -n 80 /tmp/ivi-shell.log
echo ===log-err===
grep -iE 'error|fail|assert|segfault|abort|killed|oom|warn|Glass|Shader|SceneGraph|context|EGL|GL_' /tmp/ivi-shell.log | tail -n 40
echo ===dmesg===
dmesg | tail -n 40
REMOTE
