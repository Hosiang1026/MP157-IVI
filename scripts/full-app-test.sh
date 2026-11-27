#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
OUT=/mnt/d/Github/MP157-IVI/tmp-app-test
mkdir -p "$OUT"
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
ok=0
for i in $(seq 1 12); do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ] || exit 1

"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
mkdir -p /tmp/apptest
: >/tmp/apptest/report.txt
killall -9 ivi-shell 2>/dev/null
systemctl restart ivi-shell 2>/dev/null || (cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &)
sleep 6

python3 - <<'PY'
import struct, time, os, json, glob

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2f, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
fd = open('/dev/input/event0', 'wb', buffering=0)

def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y,hold=0.06):
    ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,51)
    ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
    time.sleep(hold)
    ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.2)
def swipe(x0,y0,x1,y1,steps=12):
    ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,52)
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
    for i in range(1,steps+1):
        t=i/steps
        ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0)
        time.sleep(0.02)
    ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.35)

def alive():
    for p in os.listdir('/proc'):
        if not p.isdigit(): continue
        try: cmd=open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore')
        except: continue
        if 'ivi-shell' in cmd:
            st=open('/proc/%s/status'%p).read()
            if 'State:\tZ' in st: return 'ZOMBIE'
            rss=[l.split()[1] for l in st.splitlines() if l.startswith('VmRSS')][0]
            return 'OK:%sKB'%rss
    return 'DEAD'

def dump(name):
    w,h=1024,600
    bpp=int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
    raw=open('/dev/fb0','rb').read(w*h*(bpp//8))
    path='/tmp/apptest/%s.ppm'%name
    out=open(path,'wb'); out.write(f'P6\n{w} {h}\n255\n'.encode())
    if bpp==16:
        for i in range(0,len(raw),2):
            v=raw[i]|(raw[i+1]<<8)
            out.write(bytes((((v>>11)&0x1f)*255//31,((v>>5)&0x3f)*255//63,(v&0x1f)*255//31)))
    else:
        for i in range(0,len(raw),4):
            b,g,r,a=raw[i],raw[i+1],raw[i+2],raw[i+3]
            out.write(bytes((r,g,b)))
    out.close()
    # uniqueness proxy
    sample=raw[200000:400000]
    uniq=len(set(sample[i:i+2] for i in range(0,len(sample)-1,2))) if bpp==16 else 0
    return uniq

def home():
    tap(512,585); time.sleep(0.45)

def apps_page():
    home(); time.sleep(0.2)
    swipe(850,300,180,300); time.sleep(0.55)

def grid_xy(index):
    cols=5; gapX=24; gapY=18; left=32; top=48
    W=960; H=540; gridReserve=40
    slotW=(W-(cols-1)*gapX)//cols
    slotH=(H-gridReserve-(3-1)*gapY)//3
    gridW=cols*slotW+(cols-1)*gapX
    gridH=3*slotH+2*gapY
    gridTop=max(6,(H-gridReserve-gridH)//2)
    ox=(W-gridW)/2
    col=index%cols; row=index//cols
    x=left+ox+col*(slotW+gapX)+slotW/2
    y=top+gridTop+row*(slotH+gapY)+slotH/2
    return x,y

apps=[]
for d in glob.glob('/opt/ivi/apps/*/manifest.json'):
    obj=json.load(open(d))
    aid=os.path.basename(os.path.dirname(d))
    entry=os.path.join(os.path.dirname(d), obj.get('entry','Main.qml'))
    apps.append({
        'id': aid,
        'name': obj.get('name',aid),
        'order': int(obj.get('order',100)),
        'entry_ok': os.path.isfile(entry),
    })
apps.sort(key=lambda a:(a['order'], a['name']))

report=open('/tmp/apptest/report.txt','w')
def L(s):
    print(s); report.write(s+'\n'); report.flush()

L('ALIVE_START %s'%alive())
L('APP_COUNT %d'%len(apps))
for i,a in enumerate(apps):
    L('META %d %s %s entry=%s'%(i,a['id'],a['name'],a['entry_ok']))

# feature probes per app after open: tap likely controls then home
probes = {
    'music': [(200,520),(512,520),(800,520)],          # transport-ish
    'phone': [(200,250),(512,400),(800,500)],
    'radio': [(200,520),(512,520),(800,520)],
    'vehicle': [(200,200),(512,300),(800,450)],
    'files': [(200,200),(512,200),(200,350)],
    'settings': [(900,120),(900,175),(900,250),(700,360)], # toggles / brightness area
    'video': [(200,250),(512,520),(800,250)],
    'map': [(900,500),(120,500),(900,120)],             # zoom/nav buttons
    'dashcam': [(512,300),(200,500),(800,500)],
    'weather': [(200,200),(800,200),(512,450)],
    'carplay': [(512,400),(300,500),(700,500)],
    'androidauto': [(512,400),(300,500),(700,500)],
}

for i,a in enumerate(apps):
    mark='OPEN_%s'%a['id']
    open('/tmp/ivi-shell.log','a').write('\n===%s===\n'%mark)
    apps_page()
    x,y=grid_xy(i)
    L('TAP_OPEN %s @%.0f,%.0f before=%s'%(a['id'],x,y,alive()))
    tap(x,y); time.sleep(2.2)
    st=alive()
    uniq=dump('open_%02d_%s'%(i,a['id']))
    # interact
    for px,py in probes.get(a['id'], [(512,300)]):
        if st!='DEAD' and not st.startswith('Z'):
            tap(px,py); time.sleep(0.7)
    st2=alive()
    uniq2=dump('use_%02d_%s'%(i,a['id']))
    # check log errors since mark
    log=open('/tmp/ivi-shell.log','r',errors='ignore').read().split('===%s==='%mark)[-1]
    err_keys=[]
    for key in ('无法打开','QQmlComponent','is not a type','No such file','Failed to load','segfault','Aborted','assert'):
        if key.lower() in log.lower() or key in log:
            err_keys.append(key)
    # journal
    # status
    opened = st.startswith('OK') and st2.startswith('OK')
    status = 'PASS' if opened and a['entry_ok'] and not err_keys else ('FAIL' if not opened else 'WARN')
    L('RESULT %s %s alive=%s->%s uniq=%d->%d err=%s'%(a['id'], status, st, st2, uniq, uniq2, ','.join(err_keys) if err_keys else '-'))
    home(); time.sleep(0.5)
    if not st2.startswith('OK'):
        # try recove
        os.system('systemctl restart ivi-shell 2>/dev/null')
        time.sleep(5)
        L('RECOVER %s'%alive())

L('ALIVE_END %s'%alive())
# dock apps too
home(); time.sleep(0.3)
for i,x in enumerate([250,400,512,650,800]):
    tap(x,520); time.sleep(1.5)
    L('DOCK %d %s'% (i, alive()))
    dump('dock_%d'%i)
    home(); time.sleep(0.4)

report.close(); fd.close()
print('DONE')
PY
cat /tmp/apptest/report.txt
ls -l /tmp/apptest | head
REMOTE

# pull results
scp -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -r \
  "root@$BOARD:/tmp/apptest" "$OUT/" || true
python3 - <<'PY'
from pathlib import Path
import struct,zlib
root=Path('/mnt/d/Github/MP157-IVI/tmp-app-test/apptest')
if not root.exists():
    root=Path('/mnt/d/Github/MP157-IVI/tmp-app-test')
for ppm in sorted(root.glob('*.ppm')):
    data=ppm.read_bytes(); nl=0;i=0
    while nl<3 and i<len(data):
        if data[i]==10: nl+=1
        i+=1
    raw=data[i:]; w,h=1024,600
    if len(raw)<w*h*3: continue
    def chunk(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
    img=b''.join(b'\x00'+raw[y*w*3:(y+1)*w*3] for y in range(h))
    png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(img,2))+chunk(b'IEND',b'')
    ppm.with_suffix('.png').write_bytes(png)
    print('png', ppm.name)
print('report:')
rp=root/'report.txt'
if rp.exists(): print(rp.read_text(encoding='utf-8', errors='ignore'))
PY
