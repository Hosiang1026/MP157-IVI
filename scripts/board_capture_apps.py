#!/usr/bin/env python3
import os, struct, time

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
fd = open("/dev/input/event0", "wb", buffering=0)
os.makedirs("/tmp/apptest2", exist_ok=True)

def ev(t,c,v): fd.write(struct.pack("llHHi",0,0,t,c,v))
def tap(x,y):
    ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,81)
    ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
    time.sleep(0.05); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.15)
def swipe(x0,y0,x1,y1,steps=10):
    ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,82)
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
    for i in range(1,steps+1):
        t=i/steps
        ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0); time.sleep(0.015)
    ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0); time.sleep(0.3)
def dump(name):
    bpp=int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
    data=open("/dev/fb0","rb").read(1024*600*(bpp//8))
    open("/tmp/apptest2/%s.raw"%name,"wb").write(struct.pack("<III",1024,600,bpp)+data)
def alive():
    for p in os.listdir("/proc"):
        if not p.isdigit(): continue
        try: cmd=open("/proc/%s/cmdline"%p,"rb").read().decode("utf-8","ignore")
        except: continue
        if "ivi-shell" in cmd:
            st=open("/proc/%s/status"%p).read()
            return "Z" if "State:\tZ" in st else "OK"
    return "DEAD"
def grid_xy(index):
    cols,gapX,gapY,left,top=5,24,18,32,48
    W,H,gridReserve=960,540,40
    slotW=(W-(cols-1)*gapX)//cols
    slotH=(H-gridReserve-2*gapY)//3
    gridW=cols*slotW+(cols-1)*gapX
    gridH=3*slotH+2*gapY
    gridTop=max(6,(H-gridReserve-gridH)//2)
    ox=(W-gridW)/2
    col,row=index%cols,index//cols
    return left+ox+col*(slotW+gapX)+slotW/2, top+gridTop+row*(slotH+gapY)+slotH/2

# wait splash
os.system("systemctl restart ivi-shell >/dev/null 2>&1")
time.sleep(8)
print("start", alive())
apps=[("music",0),("phone",1),("radio",2),("vehicle",3),("files",4),("settings",5),
      ("video",6),("map",7),("dashcam",8),("weather",9),("carplay",10),("androidauto",11)]
for name,idx in apps:
    tap(512,585); time.sleep(0.35)
    swipe(850,300,180,300); time.sleep(0.5)
    x,y=grid_xy(idx)
    tap(x,y); time.sleep(2.0)
    a=alive()
    dump("ui_%s"%name)
    print(name, a)
    if a!="OK":
        os.system("systemctl restart ivi-shell >/dev/null 2>&1")
        time.sleep(8)
    else:
        tap(512,585); time.sleep(0.4)
fd.close()
print("done")
