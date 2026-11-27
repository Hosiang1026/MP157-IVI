#!/usr/bin/env python3
import time
w, h = 1024, 600
bpp = int(open('/sys/class/graphics/fb0/bits_per_pixel').read())
raw = open('/dev/fb0', 'rb').read(w * h * (bpp // 8))
best = (0, 0, 0)
pts = []
step = 4
for y in range(20, 260, step):
    for x in range(40, w - 40, step):
        if bpp == 16:
            i = (y * w + x) * 2
            v = raw[i] | (raw[i + 1] << 8)
            r = ((v >> 11) & 0x1F) * 255 // 31
            g = ((v >> 5) & 0x3F) * 255 // 63
            b = (v & 0x1F) * 255 // 31
        else:
            i = (y * w + x) * 4
            r, g, b = raw[i + 2], raw[i + 1], raw[i]
        score = r + g - b
        if r > 180 and g > 160 and b < 220 and score > best[2]:
            best = (x, y, score)
        if r > 200 and g > 190 and b > 170 and (r + g) > 400:
            pts.append((x, y, r, g, b))
print('time', time.strftime('%H:%M:%S'))
print('best', best)
if pts:
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    print('bright_bbox', min(xs), min(ys), max(xs), max(ys), 'n', len(pts))
    print('bright_center', sum(xs) // len(xs), sum(ys) // len(ys))
else:
    print('no bright core')
# expected dayFrac for now
d = time.localtime()
mins = d.tm_hour * 60 + d.tm_min + d.tm_sec / 60
day = max(0, min(1, (mins - 360) / 720))
import math
ex = int(w * (0.08 + day * 0.84))
ey = int(h * (0.36 - math.sin(day * math.pi) * 0.26))
print('expect_sun', ex, ey, 'dayFrac', round(day, 3))
