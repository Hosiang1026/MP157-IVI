#!/usr/bin/env python3
import struct, time, json

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600

fd = open("/dev/input/event0", "wb", buffering=0)


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def tap(x, y, hold=0.045):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 71)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(hold)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def swipe(x0, y0, x1, y1, steps=14, delay=0.016, release=True):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 72)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y0))
    ev(EV_SYN, 0, 0)
    for i in range(1, steps + 1):
        t = i / float(steps)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y0 + (y1 - y0) * t))
        ev(EV_SYN, 0, 0)
        time.sleep(delay)
    if release:
        ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
        ev(EV_SYN, 0, 0)


def release():
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def fb_raw():
    bpp = int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
    return open("/dev/fb0", "rb").read(W * H * (bpp // 8)), bpp


def region_stats(raw, bpp, x0, y0, x1, y1):
    step = bpp // 8
    acc = 0
    n = 0
    bright = 0
    for y in range(y0, y1, 4):
        row = y * W
        for x in range(x0, x1, 4):
            i = (row + x) * step
            if step == 2:
                v = raw[i] | (raw[i + 1] << 8)
                lum = ((v >> 11) & 31) * 8 + ((v >> 5) & 63) * 4 + (v & 31) * 8
            else:
                lum = (raw[i + 2] + raw[i + 1] + raw[i]) // 3
            acc += lum
            n += 1
            if lum > 140:
                bright += 1
    return {
        "mean": round(acc / float(n), 1),
        "bright_ratio": round(bright / float(n), 4),
    }


def sample(tag, save=False):
    raw, bpp = fb_raw()
    if save:
        open("/tmp/dock-peek-%s.rgb565" % tag, "wb").write(raw)
    dock = region_stats(raw, bpp, 300, 470, 724, 575)
    grid = region_stats(raw, bpp, 80, 90, 944, 430)
    right = region_stats(raw, bpp, 860, 90, 1010, 430)
    row = {"tag": tag, "dock": dock, "grid": grid, "right": right}
    print(
        "%-12s dock=%.3f grid=%.3f right=%.3f"
        % (tag, dock["bright_ratio"], grid["bright_ratio"], right["bright_ratio"])
    )
    return row


swipe(512, 80, 512, 520, steps=10)
time.sleep(0.35)
tap(512, 585)
time.sleep(0.45)
swipe(180, 300, 860, 300, steps=12)
time.sleep(0.45)
swipe(180, 300, 860, 300, steps=12)
time.sleep(0.5)

results = []
results.append(sample("page0", True))

swipe(780, 300, 600, 300, steps=9, delay=0.018, release=False)
time.sleep(0.05)
results.append(sample("peek_hold", True))
release()
time.sleep(0.5)
results.append(sample("peek_after", True))

swipe(860, 300, 140, 300, steps=14, delay=0.014)
time.sleep(0.55)
results.append(sample("page1", True))

swipe(260, 300, 440, 300, steps=9, delay=0.018, release=False)
time.sleep(0.05)
results.append(sample("back_hold", True))
release()
time.sleep(0.5)
results.append(sample("back_after", True))

p0, hold, after, p1, back_hold, back_after = results
checks = {
    "page0_has_dock": p0["dock"]["bright_ratio"] > 0.015,
    "peek_dock_faded": hold["dock"]["bright_ratio"] <= p0["dock"]["bright_ratio"] * 0.7,
    "peek_snaps_home": after["dock"]["bright_ratio"] >= p0["dock"]["bright_ratio"] * 0.7,
    "page1_no_dock": p1["dock"]["bright_ratio"] < max(0.025, p0["dock"]["bright_ratio"] * 0.35),
    "back_peek_no_full_dock": back_hold["dock"]["bright_ratio"] < max(0.03, p0["dock"]["bright_ratio"] * 0.45),
    "back_snaps_apps": back_after["dock"]["bright_ratio"] < max(0.025, p0["dock"]["bright_ratio"] * 0.35),
}
ok = all(checks.values())
open("/tmp/dock-peek-result.json", "w").write(
    json.dumps({"ok": ok, "checks": checks, "results": results}, ensure_ascii=False, indent=2)
)
print("---")
print(json.dumps(checks, ensure_ascii=False, indent=2))
print("PASS" if ok else "FAIL")
fd.close()
