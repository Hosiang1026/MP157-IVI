#!/usr/bin/env python3
import struct, time, json, os

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600

fd = open("/dev/input/event0", "wb", buffering=0)


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def tap(x, y, hold=0.045):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 91)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(hold)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def swipe(x0, y0, x1, y1, steps=14):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 92)
    for i in range(steps + 1):
        t = i / float(steps)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y0 + (y1 - y0) * t))
        ev(EV_SYN, 0, 0)
        time.sleep(0.016)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def fb_sig():
    bpp = int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
    raw = open("/dev/fb0", "rb").read(W * H * (bpp // 8))
    step = bpp // 8
    # sample center + mid band; ignore status/dock
    acc = 0
    n = 0
    for y in range(90, 480, 8):
        for x in range(80, 944, 8):
            i = (y * W + x) * step
            if step == 2:
                acc += raw[i] | (raw[i + 1] << 8)
            else:
                acc += raw[i] + raw[i + 1] + raw[i + 2]
            n += 1
    return acc, n, hash(raw[:: max(1, len(raw) // 4096)])


def wait_change(base, timeout_ms=3500, thresh=0.012):
    t0 = time.time()
    bacc, bn, bhash = base
    while True:
        acc, n, h = fb_sig()
        diff = abs(acc - bacc) / float(max(1, bn * 65535 if True else 1))
        # also absolute mean delta
        mean_delta = abs(acc - bacc) / float(n)
        changed = h != bhash and mean_delta > 80
        elapsed = (time.time() - t0) * 1000.0
        if changed:
            return round(elapsed, 1), True, mean_delta
        if elapsed >= timeout_ms:
            return round(elapsed, 1), False, mean_delta
        time.sleep(0.02)


def go_apps_page():
    # close any app
    swipe(512, 70, 512, 520)
    time.sleep(0.35)
    tap(512, 585)
    time.sleep(0.45)
    # wallpaper -> apps
    swipe(860, 260, 140, 260)
    time.sleep(0.7)


# HomeScreen grid approx (matches shell layout)
FW = 960
FH = 540
left, top = 32, 48
cols, rows = 5, 3
gapX, gapY = 24, 18
gridReserve = 40
slotW = (FW - (cols - 1) * gapX) // cols
slotH = (FH - gridReserve - (rows - 1) * gapY) // rows
gridW = cols * slotW + (cols - 1) * gapX
gridH = rows * slotH + (rows - 1) * gapY
gridTop = max(6, (FH - gridReserve - gridH) // 2)
ox = (FW - gridW) / 2.0


def grid_xy(index):
    i = index % 15
    col = i % cols
    row = i // cols
    x = left + ox + col * (slotW + gapX) + slotW / 2
    y = top + gridTop + row * (slotH + gapY) + slotH / 2
    return x, y


APPS = [
    (0, "music"),
    (1, "phone"),
    (2, "radio"),
    (3, "vehicle"),
    (4, "files"),
    (5, "settings"),
    (6, "video"),
    (7, "map"),
    (8, "dashcam"),
    (9, "weather"),
    (10, "carplay"),
    (11, "androidauto"),
]

results = []
go_apps_page()
for idx, name in APPS:
    go_apps_page()
    base = fb_sig()
    x, y = grid_xy(idx)
    t_tap = time.time()
    tap(x, y)
    ms, ok, delta = wait_change(base)
    # settle extra read after first change
    settle0 = time.time()
    prev = fb_sig()
    stable_ms = 0.0
    while (time.time() - settle0) < 1.2:
        time.sleep(0.04)
        cur = fb_sig()
        if abs(cur[0] - prev[0]) / float(cur[1]) < 40 and cur[2] == prev[2]:
            stable_ms = (time.time() - t_tap) * 1000.0
            break
        prev = cur
    if stable_ms <= 0:
        stable_ms = (time.time() - t_tap) * 1000.0
    row = {
        "app": name,
        "index": idx,
        "first_paint_ms": ms,
        "ok": ok,
        "stable_ms": round(stable_ms, 1),
        "delta": round(delta, 1),
        "xy": [round(x), round(y)],
    }
    results.append(row)
    print(
        "%-12s first=%6.1fms stable=%6.1fms ok=%s"
        % (name, ms, stable_ms, ok)
    )
    # back home
    swipe(512, 70, 512, 520)
    time.sleep(0.35)

fd.close()
ok_n = sum(1 for r in results if r["ok"])
firsts = [r["first_paint_ms"] for r in results if r["ok"]]
stables = [r["stable_ms"] for r in results if r["ok"]]
summary = {
    "ok": ok_n,
    "total": len(results),
    "first_avg": round(sum(firsts) / len(firsts), 1) if firsts else None,
    "first_min": min(firsts) if firsts else None,
    "first_max": max(firsts) if firsts else None,
    "stable_avg": round(sum(stables) / len(stables), 1) if stables else None,
    "stable_min": min(stables) if stables else None,
    "stable_max": max(stables) if stables else None,
    "results": results,
}
open("/tmp/app-open-timing.json", "w").write(json.dumps(summary, ensure_ascii=False, indent=2))
print("---")
print(json.dumps(summary, ensure_ascii=False))
