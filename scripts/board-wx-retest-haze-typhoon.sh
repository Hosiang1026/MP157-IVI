#!/bin/sh
set +e
python3 - <<'PY'
from pathlib import Path
p = Path('/root/.config/MP157/ivi-shell.conf')
raw = p.read_text() if p.exists() else ''
lines = [l for l in raw.splitlines()
         if not l.startswith('weatherFxEnabled=') and not l.startswith('lockTimeout=')]
out = []
inserted = False
for l in lines:
    out.append(l)
    if l.strip() == '[General]' and not inserted:
        out.append('weatherFxEnabled=true')
        out.append('lockTimeout=0')
        inserted = True
if not any(x.strip() == '[General]' for x in out):
    out = ['[General]', 'weatherFxEnabled=true', 'lockTimeout=0'] + out
elif not inserted:
    for i, l in enumerate(out):
        if l.strip() == '[General]':
            out.insert(i + 1, 'weatherFxEnabled=true')
            out.insert(i + 2, 'lockTimeout=0')
            break
p.write_text('\n'.join(out) + '\n')
print('conf ok')
PY

killall -9 ivi-shell 2>/dev/null
sleep 1
cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
pid=""
i=0
while [ $i -lt 15 ]; do
  pid=$(pidof ivi-shell 2>/dev/null | awk '{print $1}')
  [ -n "$pid" ] && break
  i=$((i + 1))
  sleep 1
done
echo "ivi pid=$pid"
sleep 3
: >/tmp/wx-retest.log

for m in haze typhoon clear rainHard blizzard; do
  echo "=== START $m ==="
  echo "$m" >/tmp/ivi-wx-preview
  sleep 0.5
  pid=$(pidof ivi-shell 2>/dev/null | awk '{print $1}')
  if [ -z "$pid" ]; then
    echo "FAIL $m no_pid" | tee -a /tmp/wx-retest.log
    continue
  fi
  echo "pid=$pid"
  t0=$(date +%s)
  last=""
  same=0
  dead=0
  while :; do
    now=$(date +%s)
    el=$((now - t0))
    [ "$el" -ge 12 ] && break
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "FAIL $m dead_at_${el}s" | tee -a /tmp/wx-retest.log
      dead=1
      break
    fi
    st=$(awk '{print $3}' /proc/$pid/stat 2>/dev/null)
    rss=$(awk '/VmRSS/{print $2}' /proc/$pid/status 2>/dev/null)
    h=$(dd if=/dev/fb0 bs=2048 skip=40 count=8 2>/dev/null | md5sum | awk '{print $1}')
    if [ -n "$last" ] && [ "$h" = "$last" ]; then
      same=$((same + 1))
    else
      same=0
    fi
    last=$h
    echo "t=${el}s st=$st same=$same rss=${rss}kB"
    sleep 1
  done
  if [ "$dead" -eq 0 ]; then
    echo "PASS $m same_final=$same" | tee -a /tmp/wx-retest.log
  else
    killall -9 ivi-shell 2>/dev/null
    sleep 1
    cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
    sleep 5
  fi
done

echo "==== SUMMARY ===="
cat /tmp/wx-retest.log
echo "==== DMESG ===="
dmesg | grep -iE 'oom|killed process|Out of memory|gpu|hang' | tail -30
ps | grep ivi-shell | grep -v grep
echo clear >/tmp/ivi-wx-preview
