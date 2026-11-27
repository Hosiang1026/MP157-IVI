#!/bin/sh
set +e
CONF=/root/.config/MP157/ivi-shell.conf
mkdir -p /root/.config/MP157
touch "$CONF"
python3 - <<'PY'
from pathlib import Path
p=Path('/root/.config/MP157/ivi-shell.conf')
lines=[l for l in p.read_text().splitlines() if not l.startswith('weatherFxEnabled=') and not l.startswith('lockTimeout=')]
out=[]
for l in lines:
    out.append(l)
    if l.strip()=='[General]':
        out.append('weatherFxEnabled=true')
        out.append('lockTimeout=0')
if not any(x.strip()=='[General]' for x in out):
    out=['[General]','weatherFxEnabled=true','lockTimeout=0']+out
elif not any(x.startswith('weatherFxEnabled=') for x in out):
    out.append('weatherFxEnabled=true')
p.write_text('\n'.join(out)+'\n')
PY
killall -9 ivi-shell 2>/dev/null
sleep 1
cd /opt/ivi
nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 6
echo clear >/tmp/ivi-wx-preview
ps | grep '[i]vi-shell'
grep -E 'weatherFx|lockTimeout' "$CONF"
