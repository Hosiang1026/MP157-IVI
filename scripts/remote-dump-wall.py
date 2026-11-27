#!/usr/bin/env python3
import struct, time, sys
EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
fd = open("/dev/input/event0", "wb", buffering=0)


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def tap(x, y):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 71)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(0.05)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


# 点分页第一点回壁纸页，避免停在应用页/半页
tap(500, 560)
time.sleep(0.35)
tap(470, 560)
time.sleep(0.8)
fd.close()
w, h = 1024, 600
bpp = int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
raw = open("/dev/fb0", "rb").read(w * h * (bpp // 8))
out = open("/tmp/fbwall.ppm", "wb")
out.write(("P6\n%d %d\n255\n" % (w, h)).encode())
if bpp == 16:
    for i in range(0, len(raw), 2):
        v = raw[i] | (raw[i + 1] << 8)
        out.write(
            bytes(
                (
                    ((v >> 11) & 0x1F) * 255 // 31,
                    ((v >> 5) & 0x3F) * 255 // 63,
                    (v & 0x1F) * 255 // 31,
                )
            )
        )
else:
    for i in range(0, len(raw), 4):
        b, g, r = raw[i], raw[i + 1], raw[i + 2]
        out.write(bytes((r, g, b)))
out.close()
print("ok", bpp, len(raw))
