#!/bin/sh
set +e
killall -9 ivi-shell 2>/dev/null
sleep 1
if [ -f /opt/ivi/ivi-shell.new ]; then
  mv -f /opt/ivi/ivi-shell.new /opt/ivi/ivi-shell
fi
chmod 755 /opt/ivi/ivi-shell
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
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null
cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
i=0
pid=""
while [ $i -lt 15 ]; do
  pid=$(pidof ivi-shell 2>/dev/null | awk '{print $1}')
  [ -n "$pid" ] && break
  i=$((i + 1))
  sleep 1
done
echo "pid=$pid"
sleep 4
echo clear >/tmp/ivi-wx-preview
sleep 1.5
python3 - <<'PY'
w,h=1024,600
bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
out=open('/tmp/sun-check.ppm','wb')
out.write(f'P6\n{w} {h}\n255\n'.encode())
if bpp==16:
  for i in range(0,len(raw),2):
    v=raw[i]|(raw[i+1]<<8)
    r=((v>>11)&0x1f)*255//31
    g=((v>>5)&0x3f)*255//63
    b=(v&0x1f)*255//31
    out.write(bytes((r,g,b)))
else:
  for i in range(0,len(raw),4):
    out.write(bytes((raw[i+2],raw[i+1],raw[i])))
out.close()
# sample sun area
cx,cy=798,72
print('bpp', bpp)
for r in (0,11,17,28,48,75,110):
  x=min(w-1,cx+r); y=cy
  o=(y*w+x)*3
  img=open('/tmp/sun-check.ppm','rb').read()
  # skip header
  j=nl=0
  while nl<3:
    if img[j]==10: nl+=1
    j+=1
  o=j+(y*w+x)*3
  print('r=%d %d %d %d'%(r,img[o],img[o+1],img[o+2]))
print('cap ok')
PY
ps | grep '[.]/ivi-shell' | grep -v grep
grep -a -o 'FFF6D8\|FFC050\|FFFFF6' /opt/ivi/ivi-shell | sort -u
