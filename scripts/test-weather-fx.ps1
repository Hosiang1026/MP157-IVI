$ErrorActionPreference = "Stop"
$BIND = "169.254.126.224"
$BOARD = "169.254.171.210"
$ROOT = "d:\Github\MP157-IVI"
$OUT = Join-Path $ROOT "tmp-wx-fx"
$ssh = @("-o","BindAddress=$BIND","-o","StrictHostKeyChecking=no","-o","UserKnownHostsFile=/dev/null","-o","ConnectTimeout=15")
New-Item -ItemType Directory -Force -Path $OUT | Out-Null

$setup = @'
mkdir -p /root/.config/MP157 /tmp/wx-fx
CONF=/root/.config/MP157/ivi-shell.conf
touch "$CONF"
grep -vE "^(weatherFxEnabled)=" "$CONF" > /tmp/ivi-keep.conf 2>/dev/null || true
echo weatherFxEnabled=true >> /tmp/ivi-keep.conf
mv /tmp/ivi-keep.conf "$CONF"
killall -9 ivi-shell 2>/dev/null
sleep 1
cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 6
ps | grep '[i]vi-shell' || true
'@
ssh @ssh "root@$BOARD" $setup
scp @ssh (Join-Path $ROOT "scripts\board-wx-capture.py") "root@${BOARD}:/tmp/board-wx-capture.py"
ssh @ssh "root@$BOARD" "python3 /tmp/board-wx-capture.py"
scp @ssh -r "root@${BOARD}:/tmp/wx-fx/*" "$OUT/"

python -c @"
from pathlib import Path
import struct, zlib
src = Path(r'$OUT')
def chunk(t,d):
  return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
n=0
for ppm in sorted(src.glob('*.ppm')):
  data=ppm.read_bytes(); i=nl=0
  while nl<3:
    if data[i]==10: nl+=1
    i+=1
  w,h=1024,600
  img=b''.join(b'\x00'+data[i+y*w*3:i+(y+1)*w*3] for y in range(h))
  png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(img,3))+chunk(b'IEND',b'')
  ppm.with_suffix('.png').write_bytes(png)
  n+=1
  print('png', ppm.stem)
print('total', n)
"@
Write-Host DONE
