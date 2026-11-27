#!/usr/bin/env python3
import struct, time

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600
Y = 100
fd = open("/dev/input/event0", "wb", buffering=0)
tid = 200


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def swipe(x0, y0, x1, y1, steps=12, delay=0.015):
    global tid
    tid += 1
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, tid)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y0))
    ev(EV_SYN, 0, 0)
    time.sleep(0.04)
    for i in range(1, steps + 1):
        t = i / float(steps)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y0 + (y1 - y0) * t))
        ev(EV_SYN, 0, 0)
        time.sleep(delay)
    time.sleep(0.03)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def kind():
    raw = open("/dev/fb0", "rb").read(W * H * 2)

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

    d, g = sat(500, 560, 280, 740), sat(90, 420, 80, 900)
    k = "home" if d > 0.35 else ("apps" if g > 0.18 else "unknown")
    print("dock=%.3f grid=%.3f => %s" % (d, g, k))
    return k


def to_home():
    for _ in range(5):
        if kind() == "home":
            return True
        swipe(200, Y, 820, Y, steps=14)
        time.sleep(0.8)
    return kind() == "home"


swipe(512, 80, 512, 520)
time.sleep(0.4)
to_home()
results = []
ok = True

# 3x 短滑往返 ~100px，每次只切一页
for i in range(3):
    if not to_home():
        ok = False
    time.sleep(0.4)
    swipe(550, Y, 450, Y)
    time.sleep(0.9)
    a = kind()
    results.append(("shortL%d" % (i + 1), a))
    if a != "apps":
        ok = False
        continue
    time.sleep(0.4)
    swipe(450, Y, 550, Y)
    time.sleep(0.9)
    b = kind()
    results.append(("shortR%d" % (i + 1), b))
    if b != "home":
        ok = False

# 长滑只切一页
to_home()
time.sleep(0.4)
results.append(("long0", kind()))
swipe(900, Y, 150, Y, steps=18, delay=0.012)
time.sleep(0.9)
l1 = kind()
results.append(("long1", l1))
swipe(900, Y, 150, Y, steps=18, delay=0.012)
time.sleep(0.9)
l2 = kind()
results.append(("long2", l2))
ok_long = results[-3][1] == "home" and l1 == "apps" and l2 == "home"
ok = ok and ok_long

print("---")
for n, k in results:
    print(n, k)
print("PASS" if ok else "FAIL")
fd.close()
