#!/bin/bash
set -eu
BIND=169.254.126.224
BOARD=169.254.171.210
ROOT=/mnt/d/Github/MP157-IVI
OUT="$ROOT/out"
mkdir -p "$OUT"
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
SCP=(scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)

capture() {
  local tag="$1"
  "${SSH[@]}" "root@$BOARD" bash -s <<REMOTE
set +e
python3 - <<'PY'
import struct,time
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,61)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
tap(512,585); time.sleep(1.0)
fd.close()
PY
echo bpp=\$(cat /sys/class/graphics/fb0/bits_per_pixel)
python3 - <<'PY'
w,h=1024,600
bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
out=open('/tmp/fbwall.ppm','wb'); out.write(f'P6\n{w} {h}\n255\n'.encode())
if bpp==16:
  for i in range(0,len(raw),2):
    v=raw[i]|(raw[i+1]<<8)
    out.write(bytes((((v>>11)&0x1f)*255//31,((v>>5)&0x3f)*255//63,(v&0x1f)*255//31)))
else:
  for i in range(0,len(raw),4):
    b,g,r=raw[i],raw[i+1],raw[i+2]
    out.write(bytes((r,g,b)))
out.close(); print('dumped',bpp)
PY
REMOTE
  "${SCP[@]}" "root@$BOARD:/tmp/fbwall.ppm" "$OUT/wall-fb-$tag.ppm"
  python3 - <<PY
from pathlib import Path
import struct,zlib,math
from PIL import Image
tag='$tag'
out=Path(r'$OUT')
ppm=Path(out/f'wall-fb-{tag}.ppm').read_bytes()
nl=0;i=0
while nl<3:
  if ppm[i]==10: nl+=1
  i+=1
raw=ppm[i:]; w,h=1024,600
def chunk(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
img=b''.join(b'\x00'+raw[y*w*3:(y+1)*w*3] for y in range(h))
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(img,3))+chunk(b'IEND',b'')
Path(out/f'wall-fb-{tag}.png').write_bytes(png)
Path(r'$ROOT/mp157-fb.png').write_bytes(png)
fb=Image.frombytes('RGB',(w,h),raw)
src_path=Path(r'$ROOT/assets/wallpapers')/ ('09.png' if tag=='09' else f'{tag}.jpg')
src=Image.open(src_path).convert('RGB')
box=(80,70,944,500)
a=fb.crop(box).convert('L'); b=src.crop(box).convert('L')
pa=list(a.getdata()); pb=list(b.getdata())
mse=sum((x-y)**2 for x,y in zip(pa,pb))/len(pa)
psnr=10*math.log10(255*255/mse) if mse else 99
def sharp(im):
  px=list(im.getdata()); W,H=im.size; d=[]
  for y in range(0,H,4):
    row=px[y*W:(y+1)*W]
    for x in range(0,W-1,4): d.append(abs(row[x]-row[x+1]))
  return sum(d)/len(d)
sky=fb.crop((200,40,800,120))
print(f'TAG={tag} psnr={psnr:.2f} mse={mse:.2f} sharp_fb={sharp(a):.2f} sharp_src={sharp(b):.2f} sky_unique={len(set(sky.getdata()))}')
PY
}

echo '=== current 01 ==='
capture 01

# switch to sharp wallpaper 02 via settings file + relaunch is heavy; tap settings is heavier.
# Instead patch conf and restart shell quickly.
"${SSH[@]}" "root@$BOARD" 'sed -i "s#wallpaper=.*#wallpaper=/opt/ivi/wallpapers/builtin/02.jpg#" /root/.config/MP157/ivi-shell.conf; killall -9 ivi-shell 2>/dev/null; cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &'
sleep 5
echo '=== sharp 02 ==='
capture 02

# restore 01
"${SSH[@]}" "root@$BOARD" 'sed -i "s#wallpaper=.*#wallpaper=/opt/ivi/wallpapers/builtin/01.jpg#" /root/.config/MP157/ivi-shell.conf; killall -9 ivi-shell 2>/dev/null; cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &'
sleep 3
echo done
