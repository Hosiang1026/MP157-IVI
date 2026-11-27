#!/usr/bin/env python3
import glob, json, os, struct, time

EV_SYN, EV_ABS = 0, 3
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2F, 0x39
ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x35, 0x36

fd = open("/dev/input/event0", "wb", buffering=0)
os.makedirs("/tmp/apptest", exist_ok=True)
report = open("/tmp/apptest/report.txt", "w")

def L(s):
    print(s, flush=True)
    report.write(s + "\n")
    report.flush()

def ev(t, c, v):
    fd.write(struct.pack("llHHi", 0, 0, t, c, v))

def tap(x, y, hold=0.05):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 61)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    ev(EV_SYN, 0, 0)
    time.sleep(hold)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)
    time.sleep(0.12)

def swipe(x0, y0, x1, y1, steps=10):
    ev(EV_ABS, ABS_MT_SLOT, 0)
    ev(EV_ABS, ABS_MT_TRACKING_ID, 62)
    ev(EV_ABS, ABS_MT_POSITION_X, int(x0))
    ev(EV_ABS, ABS_MT_POSITION_Y, int(y0))
    ev(EV_SYN, 0, 0)
    for i in range(1, steps + 1):
        t = i / steps
        ev(EV_ABS, ABS_MT_POSITION_X, int(x0 + (x1 - x0) * t))
        ev(EV_ABS, ABS_MT_POSITION_Y, int(y0 + (y1 - y0) * t))
        ev(EV_SYN, 0, 0)
        time.sleep(0.015)
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
    ev(EV_SYN, 0, 0)
    time.sleep(0.25)

def alive():
    for p in os.listdir("/proc"):
        if not p.isdigit():
            continue
        try:
            cmd = open("/proc/%s/cmdline" % p, "rb").read().decode("utf-8", "ignore")
        except Exception:
            continue
        if "ivi-shell" in cmd:
            st = open("/proc/%s/status" % p).read()
            if "State:\tZ" in st:
                return "ZOMBIE"
            rss = [l.split()[1] for l in st.splitlines() if l.startswith("VmRSS")][0]
            return "OK:%s" % rss
    return "DEAD"

def dump_raw(name):
    bpp = int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
    w, h = 1024, 600
    data = open("/dev/fb0", "rb").read(w * h * (bpp // 8))
    open("/tmp/apptest/%s.raw" % name, "wb").write(struct.pack("<III", w, h, bpp) + data)
    return bpp

def home():
    tap(512, 585)
    time.sleep(0.35)

def apps_page():
    home()
    swipe(850, 300, 180, 300)
    time.sleep(0.45)

def grid_xy(index):
    cols, gapX, gapY, left, top = 5, 24, 18, 32, 48
    W, H, gridReserve = 960, 540, 40
    slotW = (W - (cols - 1) * gapX) // cols
    slotH = (H - gridReserve - 2 * gapY) // 3
    gridW = cols * slotW + (cols - 1) * gapX
    gridH = 3 * slotH + 2 * gapY
    gridTop = max(6, (H - gridReserve - gridH) // 2)
    ox = (W - gridW) / 2
    col, row = index % cols, index // cols
    x = left + ox + col * (slotW + gapX) + slotW / 2
    y = top + gridTop + row * (slotH + gapY) + slotH / 2
    return x, y

apps = []
for d in glob.glob("/opt/ivi/apps/*/manifest.json"):
    obj = json.load(open(d))
    aid = os.path.basename(os.path.dirname(d))
    entry = os.path.join(os.path.dirname(d), obj.get("entry", "Main.qml"))
    apps.append({
        "id": aid,
        "name": obj.get("name", aid),
        "order": int(obj.get("order", 100)),
        "entry_ok": os.path.isfile(entry),
    })
apps.sort(key=lambda a: (a["order"], a["name"]))

# UI probes: open + key taps for layout/function smoke
probes = {
    "music": [(160, 160), (512, 540), (850, 540), (200, 540)],
    "phone": [(200, 140), (512, 140), (800, 140), (512, 420), (700, 520)],
    "radio": [(200, 200), (512, 520), (800, 520)],
    "vehicle": [(200, 180), (512, 300), (800, 450), (512, 520)],
    "files": [(180, 180), (400, 180), (180, 320), (800, 120)],
    "settings": [(920, 115), (920, 170), (920, 250), (750, 360), (750, 420)],
    "video": [(200, 220), (512, 520), (800, 220)],
    "map": [(900, 520), (120, 520), (900, 140), (200, 140)],
    "dashcam": [(512, 280), (200, 520), (800, 520)],
    "weather": [(200, 180), (800, 180), (512, 480)],
    "carplay": [(512, 360), (300, 520), (720, 520)],
    "androidauto": [(512, 360), (300, 520), (720, 520)],
}

L("ALIVE_START %s" % alive())
L("APP_COUNT %d" % len(apps))
for i, a in enumerate(apps):
    L("META %d %s %s entry=%s" % (i, a["id"], a["name"], a["entry_ok"]))

dump_raw("home0")
for i, a in enumerate(apps):
    mark = "OPEN_%s" % a["id"]
    open("/tmp/ivi-shell.log", "a").write("\n===%s===\n" % mark)
    apps_page()
    x, y = grid_xy(i)
    before = alive()
    tap(x, y)
    time.sleep(1.6)
    after_open = alive()
    dump_raw("open_%02d_%s" % (i, a["id"]))
    for px, py in probes.get(a["id"], [(512, 300)]):
        if after_open.startswith("OK"):
            tap(px, py)
            time.sleep(0.45)
    after_use = alive()
    dump_raw("use_%02d_%s" % (i, a["id"]))
    log = open("/tmp/ivi-shell.log", "r", errors="ignore").read().split("===%s===" % mark)[-1]
    errs = []
    for key in ("无法打开", "QQmlComponent", "is not a type", "No such file", "Failed to load", "Aborted"):
        if key in log:
            errs.append(key)
    ok = after_open.startswith("OK") and after_use.startswith("OK") and a["entry_ok"] and not errs
    status = "PASS" if ok else ("CRASH" if not after_use.startswith("OK") else "WARN")
    L("RESULT %s %s open=%s use=%s err=%s" % (
        a["id"], status, after_open, after_use, ",".join(errs) if errs else "-"))
    home()
    time.sleep(0.35)
    if not after_use.startswith("OK"):
        os.system("systemctl restart ivi-shell >/dev/null 2>&1")
        time.sleep(5)
        L("RECOVER %s" % alive())

L("ALIVE_END %s" % alive())
# scroll vehicle-like long page already probed; dock smoke
home()
for i, x in enumerate((250, 400, 512, 650, 800)):
    tap(x, 520)
    time.sleep(1.0)
    st = alive()
    dump_raw("dock_%d" % i)
    L("DOCK %d %s" % (i, st))
    home()
    time.sleep(0.3)

report.close()
fd.close()
L("DONE")
