#!/bin/sh
set +e
CONF=/root/.config/MP157/ivi-shell.conf
mkdir -p /root/.config/MP157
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
sleep 4
echo clear >/tmp/ivi-wx-preview
sleep 1

MODES="clear night fog haze dust rain rainMid rainHard thunder ponding snow snowHard blizzard typhoon"

fail=0
: >/tmp/wx-fx-stress.log
for m in $MODES; do
  echo "=== START $m ==="
  echo "$m" >/tmp/ivi-wx-preview
  sleep 0.5
  pid=$(pidof ivi-shell 2>/dev/null | awk '{print $1}')
  if [ -z "$pid" ]; then
    echo "FAIL $m crash_before" | tee -a /tmp/wx-fx-stress.log
    fail=1
    cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
    sleep 5
    continue
  fi
  t0=$(date +%s)
  dcount=0
  ok=1
  samples=0
  maxrss=0
  while :; do
    now=$(date +%s)
    el=$((now - t0))
    [ "$el" -ge 10 ] && break
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "FAIL $m dead_at_${el}s" | tee -a /tmp/wx-fx-stress.log
      fail=1
      ok=0
      break
    fi
    st=$(awk '{print $3}' /proc/$pid/stat 2>/dev/null)
    rss=$(awk '/VmRSS/{print $2}' /proc/$pid/status 2>/dev/null)
    [ -n "$rss" ] && [ "$rss" -gt "$maxrss" ] && maxrss=$rss
    samples=$((samples + 1))
    if [ "$st" = "D" ]; then
      dcount=$((dcount + 1))
    else
      dcount=0
    fi
    if [ "$dcount" -ge 5 ]; then
      echo "FAIL $m stuck_D" | tee -a /tmp/wx-fx-stress.log
      fail=1
      ok=0
      break
    fi
    sleep 1
  done
  if [ "$ok" -eq 1 ]; then
    load=$(cut -d' ' -f1-3 /proc/loadavg)
    echo "PASS $m samples=$samples maxrss=${maxrss}kB load=$load" | tee -a /tmp/wx-fx-stress.log
  else
    killall -9 ivi-shell 2>/dev/null
    sleep 1
    cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
    sleep 5
  fi
done

echo "==== SUMMARY ===="
cat /tmp/wx-fx-stress.log
echo clear >/tmp/ivi-wx-preview
if [ "$fail" -eq 0 ]; then
  echo ALL_PASS
else
  echo SOME_FAIL
fi
ps | grep ivi-shell | grep -v grep
