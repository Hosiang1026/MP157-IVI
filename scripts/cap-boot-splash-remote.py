import time
import os
import subprocess

W, H = 1024, 600
FRAME = W * H * 2
BIN = "/opt/ivi/ivi-shell-bootsplash-test"

# prevent systemd from racing
os.makedirs("/etc/systemd/system/ivi-shell.service.d", exist_ok=True)
open("/etc/systemd/system/ivi-shell.service.d/99-test.conf", "w").write("[Service]\nRestart=no\n")
subprocess.call(["systemctl", "daemon-reload"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
subprocess.call(["systemctl", "stop", "ivi-shell"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
subprocess.call(["killall", "-9", "ivi-shell", "ivi-shell-bootsplash-test", "mxapp2", "mxapp"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(2.0)
try:
    open("/sys/class/graphics/fb0/blank", "w").write("0")
except Exception:
    pass

env = os.environ.copy()
for k, v in {
    "QT_QPA_PLATFORM": "eglfs",
    "QT_QPA_EGLFS_INTEGRATION": "eglfs_viv",
    "QT_QPA_EGLFS_FB": "/dev/fb0",
    "QT_QPA_EGLFS_PHYSICAL_WIDTH": "154",
    "QT_QPA_EGLFS_PHYSICAL_HEIGHT": "87",
    "QT_QPA_FB_FORCE_FULLSCREEN": "1",
    "QSG_RENDER_LOOP": "basic",
    "QT_ENABLE_HIGHDPI_SCALING": "0",
    "QT_QPA_EGLFS_FORCE888": "1",
    "QT_EGLFS_IMX6_NO_FB_MULTI_BUFFER": "1",
    "TZ": "Asia/Shanghai",
}.items():
    env.setdefault(k, v)
if os.path.isdir("/opt/ivi/qt/lib"):
    env["LD_LIBRARY_PATH"] = "/opt/ivi/qt/lib" + ((":" + env["LD_LIBRARY_PATH"]) if env.get("LD_LIBRARY_PATH") else "")
if os.path.isdir("/opt/ivi/qt/plugins"):
    env["QT_PLUGIN_PATH"] = "/opt/ivi/qt/plugins"
if os.path.isdir("/opt/ivi/qt/qml"):
    env["QML2_IMPORT_PATH"] = "/opt/ivi/qt/qml"
if os.path.isdir("/opt/ivi/qt/lib/fonts"):
    env["QT_QPA_FONTDIR"] = "/opt/ivi/qt/lib/fonts"
if os.path.exists("/dev/input/event0"):
    env["QT_QPA_EVDEV_TOUCHSCREEN_PARAMETERS"] = "/dev/input/event0"
env.pop("QT_QPA_GENERIC_PLUGINS", None)

os.chdir("/opt/ivi")
log = open("/tmp/ivi-shell-boottest.log", "wb")
subprocess.Popen([BIN], stdout=log, stderr=subprocess.STDOUT, env=env, start_new_session=True)

def pix(raw, x, y):
    o = (y * W + x) * 2
    v = raw[o] | (raw[o + 1] << 8)
    return ((v >> 11) & 0x1F) * 255 // 31, ((v >> 5) & 0x3F) * 255 // 63, (v & 0x1F) * 255 // 31

def green_span(raw):
    xs = []
    for y in range(100, 420, 3):
        for x in range(200, 824, 3):
            r, g, b = pix(raw, x, y)
            if g > 90 and g > r + 20:
                xs.append(x)
    if not xs:
        return 0
    return max(xs) - min(xs)

t0 = time.time()
saved = 0
last_span = -1
for n in range(100):
    time.sleep(0.15)
    raw = open("/dev/fb0", "rb").read(FRAME)
    span = green_span(raw)
    tl = pix(raw, 10, 10)
    mid = pix(raw, 512, 250)
    t = time.time() - t0
    dark = tl[0] + tl[1] + tl[2] < 50
    if dark and span >= 30:
        if saved == 0 or abs(span - last_span) >= 8 or (saved < 10 and n % 4 == 0):
            saved += 1
            open("/tmp/boot-anim-%02d.rgb565" % saved, "wb").write(raw)
            print("HIT", saved, "t=%.2f" % t, "span", span, "mid", mid, flush=True)
            last_span = span
            if saved >= 10:
                break
    elif n % 8 == 0:
        print("miss t=%.2f span=%d tl=%s mid=%s" % (t, span, tl, mid), flush=True)

print("saved", saved, flush=True)
try:
    os.remove("/etc/systemd/system/ivi-shell.service.d/99-test.conf")
except Exception:
    pass
subprocess.call(["systemctl", "daemon-reload"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
subprocess.call(["systemctl", "start", "ivi-shell"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
