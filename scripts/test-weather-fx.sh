#!/bin/sh
set +e
BIND=${BIND:-169.254.126.224}
BOARD=${BOARD:-169.254.171.210}
SSH="ssh -o BindAddress=$BIND -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
OUT=/tmp/wx-fx
mkdir -p "$OUT"

$SSH root@$BOARD 'mkdir -p /root/.config/MP157
CONF=/root/.config/MP157/ivi-shell.conf
touch "$CONF"
grep -vE "^(weatherFxEnabled)=" "$CONF" > /tmp/ivi-keep.conf 2>/dev/null || true
echo weatherFxEnabled=true >> /tmp/ivi-keep.conf
mv /tmp/ivi-keep.conf "$CONF"
killall -9 ivi-shell 2>/dev/null
sleep 1
cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 5
echo clear >/tmp/ivi-wx-preview
ps | grep ivi-shell | grep -v grep
'

MODES="clear night cloudy overcast fog haze dust sandLift rain rainMid rainHard thunder ponding wetRoad freezeRain sleet snow snowMid snowHard blizzard hail frost wind typhoon"

for m in $MODES; do
  echo "=== $m ==="
  $SSH root@$BOARD "echo $m >/tmp/ivi-wx-preview; sleep 1.3
python3 - <<'PY'
import struct
w,h=1024,600
bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
out=open('/tmp/wx.ppm','wb')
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
print('ok', len(raw))
PY"
  scp -o BindAddress=$BIND -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@$BOARD:/tmp/wx.ppm "$OUT/$m.ppm" >/dev/null
done

python3 - <<PY
from pathlib import Path
import struct, zlib
src=Path("$OUT")
dst=Path("/mnt/d/Github/MP157-IVI/tmp-wx-fx")
dst.mkdir(exist_ok=True)
def chunk(t,d):
  return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
for ppm in sorted(src.glob('*.ppm')):
  data=ppm.read_bytes(); i=nl=0
  while nl<3:
    if data[i]==10: nl+=1
    i+=1
  w,h=1024,600
  img=b''.join(b'\x00'+data[i+y*w*3:i+(y+1)*w*3] for y in range(h))
  png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(img,3))+chunk(b'IEND',b'')
  (dst/(ppm.stem+'.png')).write_bytes(png)
  print('png', ppm.stem)
PY
echo DONE
