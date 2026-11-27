#!/usr/bin/env python3
import struct, time, os

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600
Y = 280
OUT = "/tmp/swipepeek"
os.makedirs(OUT, exist_ok=True)

fd = open("/dev/input/event0", "wb", buffering=0)
tid = 500


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def dump(tag):
    open("%s/%s.rgb565" % (OUT, tag), "wb").write(open("/dev/fb0", "rb").read(W * H * 2))


def analyze(tag):
    raw = open("%s/%s.rgb565" % (OUT, tag), "rb").read()

    def sat(y0, y1, x0, x1):
        hit = n = 0
        for y in range(y0, y1, 4):
            for x in range(x0, x1, 4):
                i = (y * W + x) * 2
                v = raw[i] | (raw[i + 1] << 8)
                r = (v >> 11) & 31
                g = (v >> 5) & 63
                b = v & 31
                if max(r, g >> 1, b) - min(r, g >> 1, b) > 10 and max(r, g >> 1, b) > 14:
                    hit += 1
                n += 1
        return hit / float(n)

    dock = sat(500, 560, 280, 740)
    grid = sat(90, 420, 80, 900)
    # left/right halves of grid — peek detection
    gridL = sat(90, 420, 40, 400)
    gridR = sat(90, 420, 624, 984)
    kind = "home" if dock > 0.35 else ("apps" if grid > 0.18 else "unknown")
    both = dock > 0.20 and grid > 0.18
    print("%s dock=%.3f grid=%.3f L=%.3f R=%.3f => %s%s" % (
        tag, dock, grid, gridL, gridR, kind, " BOTH" if both else ""))
    return kind, both, dock, grid


def swipe_hold_mid(x0, x1, steps=12, delay=0.02, mid_dump=None):
    global tid
    tid += 1
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, tid)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, Y)
    ev(EV_SYN, 0, 0)
    time.sleep(0.03)
    mid = steps // 2
    for i in range(1, steps + 1):
        t = i / float(steps)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, Y)
        ev(EV_SYN, 0, 0)
        time.sleep(delay)
        if mid_dump and i == mid:
            time.sleep(0.05)
            dump(mid_dump)
            analyze(mid_dump)
    time.sleep(0.02)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def swipe(x0, x1, steps=10, delay=0.012):
    global tid
    tid += 1
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, tid)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, Y)
    ev(EV_SYN, 0, 0)
    time.sleep(0.02)
    for i in range(1, steps + 1):
        t = i / float(steps)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, Y)
        ev(EV_SYN, 0, 0)
        time.sleep(delay)
    time.sleep(0.015)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def to_home():
    for _ in range(5):
        dump("tmp")
        k, _, _, _ = analyze("tmp")
        if k == "home":
            return True
        swipe(180, 860, steps=14)
        time.sleep(0.65)
    return False


# reset
swipe(512, 512, steps=2)
time.sleep(0.2)
# vertical dismiss any app
tid += 1
ev(EV_ABS, ABS_MT_SLOT, 0)
ev(EV_ABS, ABS_MT_TRACKING_ID, tid)
ev(EV_ABS, ABS_MT_POSITION_X, 512)
ev(EV_ABS, ABS_MT_POSITION_Y, 80)
ev(EV_SYN, 0, 0)
time.sleep(0.02)
for i in range(1, 10):
    t = i / 10.0
    ev(EV_ABS, ABS_MT_POSITION_Y, int(80 + 440 * t))
    ev(EV_SYN, 0, 0)
    time.sleep(0.015)
ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
ev(EV_SYN, 0, 0)
time.sleep(0.4)
to_home()
dump("0_home")
analyze("0_home")

fail = 0

# 1) home 左滑中途：不应 dock+apps 同屏
print("--- mid left from home ---")
swipe_hold_mid(600, 200, steps=14, delay=0.025, mid_dump="1_mid_left")
time.sleep(0.7)
dump("1_after_left")
k1, both1, d1, g1 = analyze("1_after_left")
_, both_mid, dm, gm = analyze("1_mid_left")
if both_mid:
    fail += 1
    print("FAIL mid-left BOTH dock+apps")
if k1 != "apps":
    fail += 1
    print("FAIL after-left expect apps")

# 2) apps 右滑中途
print("--- mid right from apps ---")
swipe_hold_mid(300, 700, steps=14, delay=0.025, mid_dump="2_mid_right")
time.sleep(0.7)
dump("2_after_right")
k2, both2, _, _ = analyze("2_after_right")
_, both_mid2, _, _ = analyze("2_mid_right")
if both_mid2:
    fail += 1
    print("FAIL mid-right BOTH dock+apps")
if k2 != "home":
    fail += 1
    print("FAIL after-right expect home")

# 3) home 右滑 wrap 到 apps，再右滑回 home
print("--- wrap rights ---")
to_home()
swipe(300, 700, steps=6, delay=0.008)  # wrap home->apps
time.sleep(0.55)
dump("3_wrap1")
k3, b3, _, _ = analyze("3_wrap1")
swipe_hold_mid(300, 700, steps=14, delay=0.025, mid_dump="3_mid_wrap2")
time.sleep(0.7)
dump("3_wrap2")
k4, b4, _, _ = analyze("3_wrap2")
_, bmid3, _, _ = analyze("3_mid_wrap2")
if bmid3 or b3 or b4:
    fail += 1
    print("FAIL wrap BOTH")
if k3 != "apps":
    fail += 1
    print("FAIL wrap1 expect apps got", k3)
if k4 != "home":
    fail += 1
    print("FAIL wrap2 expect home got", k4)

# 4) 快速同向
print("--- fast left x4 ---")
to_home()
seq = []
exp = ["apps", "home", "apps", "home"]
for i in range(4):
    swipe(620, 500, steps=4, delay=0.006)
    time.sleep(0.5)
    dump("4_fast%d" % (i + 1))
    k, b, _, _ = analyze("4_fast%d" % (i + 1))
    seq.append(k)
    if b:
        fail += 1
        print("FAIL fast BOTH", i + 1)
    if k != exp[i]:
        fail += 1
        print("FAIL fast", i + 1, "expect", exp[i], "got", k)

print("---")
print("seq", seq)
print("PASS" if fail == 0 else "FAIL count=%d" % fail)
fd.close()
