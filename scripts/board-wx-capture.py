#!/usr/bin/env python3
import os, time

modes = [
    "clear", "night", "cloudy", "overcast", "fog", "haze", "dust", "sandLift",
    "rain", "rainMid", "rainHard", "thunder", "ponding", "wetRoad", "freezeRain", "sleet",
    "snow", "snowMid", "snowHard", "blizzard", "hail", "frost", "wind", "typhoon",
]
os.makedirs("/tmp/wx-fx", exist_ok=True)
open("/tmp/ivi-wx-preview", "w").write("clear\n")
time.sleep(1.5)
bpp = int(open("/sys/class/graphics/fb0/bits_per_pixel").read())
wh = open("/sys/class/graphics/fb0/virtual_size").read().strip().split(",")
w, h = int(wh[0]), int(wh[1])
open("/tmp/wx-fx/meta.txt", "w").write("%d %d %d\n" % (w, h, bpp))
for m in modes:
    open("/tmp/ivi-wx-preview", "w").write(m + "\n")
    time.sleep(1.5)
    data = open("/dev/fb0", "rb").read(w * h * (bpp // 8))
    open("/tmp/wx-fx/%s.raw" % m, "wb").write(data)
    # nonzero sample as sanity
    sample = sum(1 for i in range(0, min(len(data), 4096), 16) if data[i] or data[i + 1])
    print("captured", m, "nz", sample, flush=True)
open("/tmp/ivi-wx-preview", "w").write("clear\n")
print("done", flush=True)
