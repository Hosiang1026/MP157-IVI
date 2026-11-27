#!/bin/bash
set -euo pipefail
BIND=169.254.126.224
BOARD=169.254.171.210
OUTDIR=/mnt/d/Github/MP157-IVI/tmp-app-shots
mkdir -p "$OUTDIR"
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20)

"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
# ensure ivi running
if ! ps | grep -v grep | grep -q '[.]/ivi-shell\|ivi-shell'; then
  cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
  sleep 4
fi
: >/tmp/app-open-test.log
python3 - <<'PY'
import os, struct, time, glob, json

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2f, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
SYN_REPORT = 0

fd = open('/dev/input/event0', 'wb', buffering=0)

def ev(typ, code, val):
    fd.write(struct.pack('llHHi', 0, 0, typ, code, val))

def tap(x, y, hold=0.05):
    x, y = int(x), int(y)
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 7)
    ev(EV_ABS, ABS_MT_POSITION_X, x)
    ev(EV_ABS, ABS_MT_POSITION_Y, y)
    ev(EV_SYN, SYN_REPORT, 0)
    time.sleep(hold)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, SYN_REPORT, 0)
    time.sleep(0.15)

def swipe(x0, y0, x1, y1, steps=12, dt=0.02):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 8)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y0))
    ev(EV_SYN, SYN_REPORT, 0)
    time.sleep(0.02)
    for i in range(1, steps+1):
        t = i/steps
        x = x0 + (x1-x0)*t
        y = y0 + (y1-y0)*t
        ev(EV_ABS, ABS_MT_POSITION_X, int(x))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
        ev(EV_SYN, SYN_REPORT, 0)
        time.sleep(dt)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, SYN_REPORT, 0)
    time.sleep(0.35)

def dump_fb(path):
    w,h=1024,600
    bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
    raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
    out=open(path,'wb')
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
            b,g,r,a=raw[i],raw[i+1],raw[i+2],raw[i+3]
            out.write(bytes((r,g,b)))
    out.close()

def fb_stats():
    w,h=1024,600
    bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
    raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
    # center 200x100 sample uniqueness + mean brightness
    cx0,cy0=412,250
    vals=[]
    if bpp==16:
        for y in range(cy0, cy0+100):
            for x in range(cx0, cx0+200):
                i=(y*w+x)*2
                vals.append(raw[i]|(raw[i+1]<<8))
    uniq=len(set(vals))
    mean=sum(vals)/max(1,len(vals))
    return uniq, mean

# layout approx for page-1 grid inside home area (y offset +40 status)
# flick: x=32..992 (w=960), y_home=40+8=48, h=540
W=960
H=540
left=32
top=48
cols,rows=5,3
gapX,gapY=24,18
gridReserveApps=40
slotW=(W-(cols-1)*gapX)//cols
slotH=(H-gridReserveApps-(rows-1)*gapY)//rows
gridW=cols*slotW+(cols-1)*gapX
gridH=rows*slotH+(rows-1)*gapY
gridTop=max(6,(H-gridReserveApps-gridH)//2)
ox=(W-gridW)/2

def grid_xy(index):
    i=index%15
    col=i%cols
    row=i//cols
    x=left+ox+col*(slotW+gapX)+slotW/2
    y=top+gridTop+row*(slotH+gapY)+slotH/2
    return x,y

# discover apps order (manifest order field)
apps=[]
for d in sorted(glob.glob('/opt/ivi/apps/*/manifest.json')):
    obj=json.load(open(d))
    app_id=os.path.basename(os.path.dirname(d))
    entry=os.path.join(os.path.dirname(d), obj.get('entry','Main.qml'))
    apps.append({
        'id': app_id,
        'name': obj.get('name', app_id),
        'order': int(obj.get('order',100)),
        'dock': bool(obj.get('dock', False)),
        'dockOrder': int(obj.get('dockOrder',100)),
        'entry_ok': os.path.isfile(entry),
    })
apps.sort(key=lambda a: (a['order'], a['name']))

log=open('/tmp/app-open-test.log','w')
def L(s):
    print(s)
    log.write(s+'\n'); log.flush()

L('APPS=%d'%len(apps))
for a in apps:
    L('META %s entry_ok=%s name=%s'%(a['id'], a['entry_ok'], a['name']))

# clear log marke
open('/tmp/ivi-shell.log','a').write('\n===APP_OPEN_TEST_BEGIN===\n')

# go home
tap(512, 585)
time.sleep(0.5)
# swipe to apps page
swipe(800, 300, 200, 300)
time.sleep(0.6)
dump_fb('/tmp/page1.ppm')
u0,m0=fb_stats()
L('PAGE1 uniq=%d mean=%.1f'%(u0,m0))

results=[]
for idx,a in enumerate(apps):
    # ensure on apps page
    swipe(800, 300, 200, 300)
    time.sleep(0.4)
    x,y=grid_xy(idx)
    L('TAP %s @%.0f,%.0f'%(a['id'],x,y))
    mark='===OPEN_%s==='%a['id']
    open('/tmp/ivi-shell.log','a').write('\n'+mark+'\n')
    tap(x,y)
    time.sleep(1.4)
    dump_fb('/tmp/app_%s.ppm'%a['id'])
    u,m=fb_stats()
    # home bar close
    tap(512, 585)
    time.sleep(0.5)
    # parse recent log for errors
    err=False
    try:
        txt=open('/tmp/ivi-shell.log','r',errors='ignore').read().split(mark)[-1]
        for key in ('无法打开','Error','error:','failed to','Failed','QQmlComponent','is not a type','No such file'):
            if key in txt and 'APP_OPEN_TEST' not in key:
                # ignore noisy touch debug
                if 'TouchPoint' in txt and key in ('Error',):
                    continue
                if key in txt:
                    err=True
                    break
        # tighter: look for Loader/QML failure lines
        for line in txt.splitlines():
            low=line.lower()
            if 'qqml' in low and 'error' in low:
                err=True
            if 'failed to load' in low or 'no such file' in low:
                err=True
            if 'is not a type' in low:
                err=True
    except Exception as e:
        L('logparse_fail %s'%e)
    # heuristic: opened UI usually changes center stats a lot vs wallpaper page
    changed = abs(u-u0)>30 or abs(m-m0)>200
    ok = a['entry_ok'] and not er
    # if screen barely changed, mark suspect
    suspect = a['entry_ok'] and not err and not changed
    status = 'OK' if ok and not suspect else ('SUSPECT' if suspect else 'FAIL')
    L('RESULT %s %s uniq=%d mean=%.1f changed=%s err=%s'%(a['id'], status, u, m, changed, err))
    results.append((a['id'], status))

# also test dock icons on page 0 (first 5 dock by dockOrder)
tap(512,585)
time.sleep(0.3)
swipe(200,300,800,300)  # back page0
time.sleep(0.5)
dock=[a for a in apps if a['dock']]
dock.sort(key=lambda a:a['dockOrder'])
# dock bar roughly centered bottom; icon size ~118, gap 18
n=len(dock[:5])
cell=118
gap=18
total=n*cell+(n-1)*gap
x0=512-total/2+cell/2
y_dock=600-18-12-cell/2  # approx
for i,a in enumerate(dock[:5]):
    x=x0+i*(cell+gap)
    L('DOCKTAP %s @%.0f,%.0f'%(a['id'],x,y_dock))
    open('/tmp/ivi-shell.log','a').write('\n===DOCK_%s===\n'%a['id'])
    tap(x,y_dock)
    time.sleep(1.2)
    dump_fb('/tmp/dock_%s.ppm'%a['id'])
    tap(512,585)
    time.sleep(0.45)

L('DONE')
for id,st in results:
    L('SUMMARY %s %s'%(id,st))
log.close()
fd.close()
PY
cat /tmp/app-open-test.log
ls -l /tmp/app_*.ppm /tmp/dock_*.ppm /tmp/page1.ppm 2>/dev/null | head
REMOTE

# pull key shots
mkdir -p "$OUTDIR"
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "root@$BOARD:/tmp/app-open-test.log" "$OUTDIR/app-open-test.log" || true
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  "root@$BOARD:/tmp/*.ppm" "$OUTDIR/" || true

python3 - <<PY
from pathlib import Path
import struct,zlib,glob
outdir=Path('/mnt/d/Github/MP157-IVI/tmp-app-shots')
for ppm in sorted(outdir.glob('*.ppm')):
    data=ppm.read_bytes()
    nl=0;i=0
    while nl<3 and i<len(data):
        if data[i]==10: nl+=1
        i+=1
    raw=data[i:]; w,h=1024,600
    if len(raw)<w*h*3: continue
    def chunk(t,d):
        return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
    raw_img=b''.join(b'\x00'+raw[y*w*3:(y+1)*w*3] for y in range(h))
    png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(raw_img,3))+chunk(b'IEND',b'')
    ppm.with_suffix('.png').write_bytes(png)
    print('png', ppm.name)
PY
cat "$OUTDIR/app-open-test.log"
