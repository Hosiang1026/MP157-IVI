#!/bin/sh
set +e
python3 - <<'PY'
import struct,time,os,array
EV_SYN,EV_ABS=0,3
ABS_MT_SLOT,ABS_MT_TRACKING_ID=0x2f,0x39
ABS_MT_POSITION_X,ABS_MT_POSITION_Y=0x35,0x36
W,H=1024,600
fd=open('/dev/input/event0','wb',buffering=0)
def ev(t,c,v): fd.write(struct.pack('llHHi',0,0,t,c,v))
def tap(x,y):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,511)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y)); ev(EV_SYN,0,0)
  time.sleep(0.04); ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def swipe(x0,y0,x1,y1,steps=10,delay=0.016):
  ev(EV_ABS,ABS_MT_SLOT,0); ev(EV_ABS,ABS_MT_TRACKING_ID,512)
  ev(EV_ABS,ABS_MT_POSITION_X,int(x0)); ev(EV_ABS,ABS_MT_POSITION_Y,int(y0)); ev(EV_SYN,0,0)
  for i in range(1,steps+1):
    t=i/steps
    ev(EV_ABS,ABS_MT_POSITION_X,int(x0+(x1-x0)*t))
    ev(EV_ABS,ABS_MT_POSITION_Y,int(y0+(y1-y0)*t)); ev(EV_SYN,0,0); time.sleep(delay)
  ev(EV_ABS,ABS_MT_TRACKING_ID,-1); ev(EV_SYN,0,0)
def dump(path):
  open(path,'wb').write(open('/dev/fb0','rb').read(W*H*2))
def analyze(path, tag):
  raw=open(path,'rb').read()
  px=array.array('H'); px.frombytes(raw)
  # sample vertical gaps between bright tile centers in left-mid columns
  def lum(x,y):
    v=px[y*W+x]; r=(v>>11)&31; g=(v>>5)&63; b=v&31
    return r*8+g*4+b*8
  # find rows with many bright pixels in icon band
  scores=[]
  for y in range(50,540):
    bright=0
    for x in range(60,960,4):
      if lum(x,y)>140: bright+=1
    scores.append(bright)
  thr=max(8, int(sorted(scores)[int(len(scores)*0.85)]))
  bands=[]; on=False; s=0
  for i,v in enumerate(scores):
    if v>=thr and not on: on=True; s=i
    elif v<thr and on:
      on=False; bands.append((50+s,50+i,i-s))
  if on: bands.append((50+s,540,len(scores)-s))
  # merge nearby
  merged=[]
  for b in bands:
    if merged and b[0]-merged[-1][1]<12:
      merged[-1]=(merged[-1][0], b[1], b[1]-merged[-1][0])
    else:
      merged.append(b)
  print(tag, 'bands', [(a,b,h) for a,b,h in merged[:10]], 'n', len(merged))
  if len(merged)>=2:
    gaps=[merged[i+1][0]-merged[i][1] for i in range(len(merged)-1)]
    print(tag, 'gaps_between_bands', gaps, 'min', min(gaps))
tap(512,585); time.sleep(0.5)
tap(512,585); time.sleep(0.6)
# full swipe to apps page
swipe(820,300,180,300,steps=14,delay=0.015)
time.sleep(0.7)
dump('/tmp/home-page1.rgb565'); analyze('/tmp/home-page1.rgb565','page1')
# light swipes not to end
for k in range(5):
  swipe(640,290,500,290,steps=7,delay=0.018)  # ~140px light
  time.sleep(0.28)
  dump('/tmp/home-mid%d.rgb565'%k)
  analyze('/tmp/home-mid%d.rgb565'%('mid%d'%k if False else k))
  swipe(420,290,560,290,steps=7,delay=0.018)
  time.sleep(0.35)
time.sleep(0.4)
dump('/tmp/home-after-light.rgb565'); analyze('/tmp/home-after-light.rgb565','after')
print('alive', any('./ivi-shell' in open('/proc/%s/cmdline'%p,'rb').read().decode('utf-8','ignore') for p in os.listdir('/proc') if p.isdigit()))
fd.close()
PY
