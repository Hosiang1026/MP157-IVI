#!/usr/bin/env python3
import struct, time, json, os, subprocess

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600
fd = open("/dev/input/event0", "wb", buffering=0)


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def tap(x, y, hold=0.05):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 101)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(hold)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def swipe(x0, y0, x1, y1, steps=12):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 102)
    for i in range(steps + 1):
        t = i / float(steps)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y0 + (y1 - y0) * t))
        ev(EV_SYN, 0, 0)
        time.sleep(0.016)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)


def mem():
    out = open("/proc/meminfo").read()
    d = {}
    for line in out.splitlines():
        k, v = line.split(":")
        d[k] = int(v.strip().split()[0])
    return d["MemAvailable"], d["MemFree"], d["MemTotal"]


def rss():
    for line in open("/proc/%d/status" % os.getpid()):
        pass
    pid = None
    for p in os.listdir("/proc"):
        if not p.isdigit():
            continue
        try:
            cmd = open("/proc/%s/cmdline" % p, "rb").read().decode("utf-8", "ignore")
        except Exception:
            continue
        if "./ivi-shell" in cmd and "bash" not in cmd:
            pid = int(p)
            break
    if not pid:
        return None, None
    st = open("/proc/%d/status" % pid).read()
    vmrss = None
    for line in st.splitlines():
        if line.startswith("VmRSS:"):
            vmrss = int(line.split()[1])
    return pid, vmrss


def fb_mean():
    bpp = int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
    raw = open("/dev/fb0", "rb").read(W * H * (bpp // 8))
    step = bpp // 8
    acc = 0
    n = 0
    for y in range(100, 500, 10):
        for x in range(100, 900, 10):
            i = (y * W + x) * step
            if step == 2:
                v = raw[i] | (raw[i + 1] << 8)
                acc += ((v >> 11) & 31) + ((v >> 5) & 63) + (v & 31)
            else:
                acc += raw[i] + raw[i + 1] + raw[i + 2]
            n += 1
    return acc / float(n), hash(raw[:: max(1, len(raw) // 2048)])


def wait_paint(base_mean, base_hash, timeout=4.0):
    t0 = time.time()
    while time.time() - t0 < timeout:
        m, h = fb_mean()
        if h != base_hash and abs(m - base_mean) > 2.5:
            return (time.time() - t0) * 1000.0, True, m
        time.sleep(0.025)
    return (time.time() - t0) * 1000.0, False, fb_mean()[0]


# close app / go home apps page
swipe(512, 80, 512, 540)
time.sleep(0.4)
tap(512, 585)
time.sleep(0.5)
# ensure page 1 (apps): swipe left from home if needed
swipe(800, 280, 200, 280)
time.sleep(0.6)

# carplay grid index 10 -> row1 col0 on page1? installed order
# page1 icons: index 0..14 of AppCatalog; carplay typically index 10
FW, FH = 1008, 580
cols, rows, gapX, gapY = 5, 3, 24, 18
slotW = (FW - (cols - 1) * gapX) // cols
slotH = (FH - 40 - (rows - 1) * gapY) // rows
gridW = cols * slotW + (cols - 1) * gapX
gridH = rows * slotH + (rows - 1) * gapY
gridTop = max(6, (FH - 90 - gridH) // 2)
ox = (FW - gridW) / 2.0
left, top = 8 + 8, 8 + 40


def xy(index):
    col = index % cols
    row = index // cols
    return left + ox + col * (slotW + gapX) + slotW / 2, top + gridTop + row * (slotH + gapY) + slotH / 2


samples = []
for name, idx in [("settings", 5), ("carplay", 10), ("carplay2", 10)]:
    swipe(512, 80, 512, 540)
    time.sleep(0.35)
    tap(512, 585)
    time.sleep(0.45)
    swipe(800, 280, 200, 280)
    time.sleep(0.55)
    avail0, free0, total = mem()
    pid, rss0 = rss()
    base_m, base_h = fb_mean()
    x, y = xy(idx if name != "carplay2" else 10)
    t0 = time.time()
    tap(x, y)
    first_ms, ok, m1 = wait_paint(base_m, base_h)
    # settle
    stable = first_ms
    prev_m, prev_h = fb_mean()
    while (time.time() - t0) < 2.5:
        time.sleep(0.05)
        cur_m, cur_h = fb_mean()
        if abs(cur_m - prev_m) < 1.2 and cur_h == prev_h:
            stable = (time.time() - t0) * 1000.0
            break
        prev_m, prev_h = cur_m, cur_h
    time.sleep(0.3)
    avail1, free1, _ = mem()
    pid, rss1 = rss()
    row = {
        "app": name,
        "first_ms": round(first_ms, 1),
        "stable_ms": round(stable, 1),
        "ok": ok,
        "rss0_kb": rss0,
        "rss1_kb": rss1,
        "avail0_kb": avail0,
        "avail1_kb": avail1,
        "xy": [int(x), int(y)],
    }
    samples.append(row)
    print(json.dumps(row, ensure_ascii=False))

fd.close()
open("/tmp/carplay-open-timing.json", "w").write(json.dumps(samples, ensure_ascii=False, indent=2))
print("DONE")
