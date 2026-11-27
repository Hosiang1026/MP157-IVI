#!/usr/bin/env python3
import struct, time
EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
fd = open("/dev/input/event0", "wb", buffering=0)


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def tap(x, y):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 83)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(0.05)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def swipe(x0, y0, x1, y1, steps=12):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 84)
    for i in range(steps + 1):
        t = i / float(steps)
        x = int(x0 + (x1 - x0) * t)
        y = int(y0 + (y1 - y0) * t)
        ev(EV_ABS, ABS_MT_POSITION_X, x)
        ev(EV_ABS, ABS_MT_POSITION_Y, y)
        ev(EV_SYN, 0, 0)
        time.sleep(0.016)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


# 关应用：顶部下拉 / 底条上滑
swipe(512, 70, 512, 520)
time.sleep(0.5)
tap(512, 585)
time.sleep(0.5)
# 壁纸页 -> 应用页
swipe(860, 260, 140, 260)
time.sleep(1.0)
fd.close()

w, h = 1024, 600
bpp = int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
raw = open("/dev/fb0", "rb").read(w * h * (bpp // 8))
out = open("/tmp/fbwall.ppm", "wb")
out.write(("P6\n%d %d\n255\n" % (w, h)).encode())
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
out.close()
print("ok apps", bpp)
