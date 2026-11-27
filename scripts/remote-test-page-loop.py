#!/usr/bin/env python3
import struct, time

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600

fd = open("/dev/input/event0", "wb", buffering=0)


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def tap(x, y):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 70)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(0.05)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def swipe(x0, y0, x1, y1, steps=18, delay=0.012):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 71)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y0))
    ev(EV_SYN, 0, 0)
    for i in range(1, steps + 1):
        t = i / float(steps)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y0 + (y1 - y0) * t))
        ev(EV_SYN, 0, 0)
        time.sleep(delay)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def dump(tag):
    open("/tmp/ploop-%s.rgb565" % tag, "wb").write(open("/dev/fb0", "rb").read(W * H * 2))


def page_kind(tag):
    raw = open("/tmp/ploop-%s.rgb565" % tag, "rb").read()

    def sat_count(y0, y1, x0, x1):
        hit = 0
        n = 0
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

    dock = sat_count(500, 560, 280, 740)
    grid = sat_count(90, 420, 80, 900)
    kind = "home" if dock > 0.35 else ("apps" if grid > 0.18 else "unknown")
    print("%s dock=%.3f grid=%.3f => %s" % (tag, dock, grid, kind))
    return kind


swipe(512, 70, 512, 540)
time.sleep(0.4)
tap(512, 585)
time.sleep(0.5)
# go page0
swipe(140, 300, 900, 300)
time.sleep(0.55)
swipe(140, 300, 900, 300)
time.sleep(0.55)
dump("p0")
p0 = page_kind("p0")

swipe(900, 300, 140, 300)
time.sleep(0.6)
dump("p1")
p1 = page_kind("p1")

# wrap forward: apps -> home
swipe(900, 300, 140, 300)
time.sleep(0.65)
dump("wrap0")
w0 = page_kind("wrap0")

# wrap backward: home -> apps
swipe(140, 300, 900, 300)
time.sleep(0.65)
dump("wrap1")
w1 = page_kind("wrap1")

ok = p0 == "home" and p1 == "apps" and w0 == "home" and w1 == "apps"
print("PASS" if ok else "FAIL", {"p0": p0, "p1": p1, "wrap0": w0, "wrap1": w1})
fd.close()
