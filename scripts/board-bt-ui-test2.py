#!/usr/bin/env python3
import glob, json, os, struct, time

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36
W, H = 1024, 600
OUT = "/tmp/bttest2"
os.makedirs(OUT, exist_ok=True)
fd = open("/dev/input/event0", "wb", buffering=0)


def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))


def tap(x, y, hold=0.05):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 81)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(hold)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)
    time.sleep(0.25)


def swipe(x0, y0, x1, y1, steps=12):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 82)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y0))
    ev(EV_SYN, 0, 0)
    for i in range(1, steps + 1):
        t = i / steps
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y0 + (y1 - y0) * t))
        ev(EV_SYN, 0, 0)
        time.sleep(0.02)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)
    time.sleep(0.35)


def dump_raw(name):
    bpp = int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
    raw = open("/dev/fb0", "rb").read(W * H * (bpp // 8))
    path = "%s/%s.rgb" % (OUT, name)
    open(path, "wb").write(raw)
    open("%s/%s.bpp" % (OUT, name), "w").write(str(bpp))
    print("dump", path, len(raw))


def grid_xy(index):
    cols = 5
    gap_x, gap_y = 24, 18
    left, top = 32, 48
    slot_w = (960 - (cols - 1) * gap_x) // cols
    slot_h = (540 - 40 - 2 * gap_y) // 3
    grid_w = cols * slot_w + (cols - 1) * gap_x
    grid_h = 3 * slot_h + 2 * gap_y
    grid_top = max(6, (540 - 40 - grid_h) // 2)
    ox = (960 - grid_w) / 2
    col = index % cols
    row = index // cols
    x = left + ox + col * (slot_w + gap_x) + slot_w / 2
    y = top + grid_top + row * (slot_h + gap_y) + slot_h / 2
    return x, y


apps = []
for d in glob.glob("/opt/ivi/apps/*/manifest.json"):
    obj = json.load(open(d))
    aid = os.path.basename(os.path.dirname(d))
    apps.append({"id": aid, "name": obj.get("name", aid), "order": int(obj.get("order", 100))})
apps.sort(key=lambda a: (a["order"], a["name"]))
idx = {a["id"]: i for i, a in enumerate(apps)}


def open_app(aid):
    tap(512, 585)
    time.sleep(0.5)
    swipe(850, 300, 180, 300)
    time.sleep(0.6)
    x, y = grid_xy(idx[aid])
    print("OPEN", aid, int(x), int(y))
    tap(x, y)
    time.sleep(2.0)


open_app("settings")
dump_raw("01-settings")
# open BT sheet: left side of bluetooth row (~y 95 in content)
tap(200, 95)
time.sleep(1.2)
dump_raw("02-sheet")
# wait for auto startScan from openBtSheet (12s) + list
time.sleep(14.0)
dump_raw("03-after-autoscan")
# manual scan again
tap(940, 150)
time.sleep(14.0)
dump_raw("04-after-manual-scan")
print("DONE")
fd.close()
