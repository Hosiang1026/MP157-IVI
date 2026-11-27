#!/usr/bin/env python3
import struct, time

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600
Y = 280

fd = open("/dev/input/event0", "wb", buffering=0)
tid = 400


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def swipe(x0, y0, x1, y1, steps=5, delay=0.008):
    global tid
    tid += 1
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, tid)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y0))
    ev(EV_SYN, 0, 0)
    time.sleep(0.015)
    for i in range(1, steps + 1):
        t = i / float(steps)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y0 + (y1 - y0) * t))
        ev(EV_SYN, 0, 0)
        time.sleep(delay)
    time.sleep(0.01)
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
        swipe(200, Y, 860, Y, steps=12, delay=0.012)
        time.sleep(0.7)
    return kind() == "home"


# 先回 home
swipe(512, 70, 512, 520, steps=8, delay=0.012)
time.sleep(0.35)
to_home()
results = []
s0 = kind()
results.append(("start", s0))

# 同一方向（向左=去下一页）连续快速短滑 4 次，每次应只翻一页
# home -> apps -> home(wrap) -> apps -> home(wrap)
expect = ["apps", "home", "apps", "home"]
ok = s0 == "home"
for i in range(4):
    swipe(620, Y, 500, Y, steps=4, delay=0.006)
    time.sleep(0.55)
    k = kind()
    results.append(("fastL%d" % (i + 1), k))
    if k != expect[i]:
        ok = False

print("---")
for n, k in results:
    print(n, k)
print("PASS" if ok else "FAIL")
fd.close()
