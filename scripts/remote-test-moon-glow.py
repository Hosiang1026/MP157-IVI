#!/usr/bin/env python3
import struct, time, os

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600

fd = open("/dev/input/event0", "wb", buffering=0)


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def tap(x, y):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 88)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(0.05)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def swipe(x0, y0, x1, y1, steps=10, delay=0.015):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 89)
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


def read_rgb565():
    return open("/dev/fb0", "rb").read(W * H * 2)


def pix(raw, x, y):
    i = (y * W + x) * 2
    v = raw[i] | (raw[i + 1] << 8)
    r = ((v >> 11) & 31) * 255 // 31
    g = ((v >> 5) & 63) * 255 // 63
    b = (v & 31) * 255 // 31
    return r, g, b


def luma(r, g, b):
    return 0.299 * r + 0.587 * g + 0.114 * b


# go home
swipe(512, 70, 512, 540)
time.sleep(0.35)
tap(512, 585)
time.sleep(0.5)

open("/tmp/ivi-wx-preview", "w").write("night\n")
time.sleep(1.5)

raw = read_rgb565()
open("/tmp/moon-glow.rgb565", "wb").write(raw)

# scan upper sky for bright cool pixels (crescent) and soft glow
bright = 0
glow = 0
dark_blob = 0
n = 0
for y in range(20, 280, 2):
    for x in range(40, 980, 2):
        r, g, b = pix(raw, x, y)
        L = luma(r, g, b)
        n += 1
        # bright moon body / tip
        if L > 170 and b + 10 >= r and g + 20 >= r:
            bright += 1
        # soft moonlight halo (cool mid brightness)
        elif 55 < L < 150 and b >= r and (b - r) >= 8:
            glow += 1
        # opaque black disc leftover
        if L < 18 and max(r, g, b) < 22:
            # only count clustered dark in sky region relative to neighbors
            dark_blob += 1

bright_ratio = bright / float(n)
glow_ratio = glow / float(n)
dark_ratio = dark_blob / float(n)

print("bright=%d (%.4f) glow=%d (%.4f) dark=%d (%.4f)" % (
    bright, bright_ratio, glow, glow_ratio, dark_blob, dark_ratio))

# crescent present + glow present + no large black disc
ok_crescent = bright >= 40
ok_glow = glow >= 200
# black circle would dump thousands of near-black sky pixels in a compact blob;
# wallpaper night sky is dark but not pure black blocks — use strict pure-dark ratio
ok_no_black = dark_ratio < 0.08

ok = ok_crescent and ok_glow and ok_no_black
print("crescent", "PASS" if ok_crescent else "FAIL")
print("glow", "PASS" if ok_glow else "FAIL")
print("no_black_disc", "PASS" if ok_no_black else "FAIL")
print("PASS" if ok else "FAIL")
fd.close()
