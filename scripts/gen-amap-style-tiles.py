#!/usr/bin/env python3
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1] / "assets" / "maps" / "tiles"
CENTER_LAT = 30.2630
CENTER_LON = 120.1425
ZOOMS = (12, 13, 14, 15, 16)
RADIUS = {12: 2, 13: 3, 14: 4, 15: 5, 16: 6}
SIZE = 256

# 高德浅色底
C_LAND = (245, 243, 240)
C_PARK = (200, 230, 201)
C_WATER = (166, 210, 235)
C_BLOCK = (235, 232, 226)
C_ROAD_M = (255, 255, 255)
C_ROAD_M_EDGE = (210, 210, 205)
C_ROAD_P = (255, 230, 160)
C_ROAD_P_EDGE = (230, 190, 110)
C_LABEL = (50, 50, 50)
C_HALO = (255, 255, 255)

POIS = [
    (30.2705, 120.1405, "黄龙体育中心", 1),
    (30.2420, 120.1480, "西湖", 0),
    (30.2741, 120.1551, "武林广场", 1),
    (30.2910, 120.2120, "杭州东站", 1),
    (30.3080, 120.0850, "浙大紫金港", 1),
    (30.2740, 120.0630, "西溪湿地", 0),
    (30.2425, 120.1700, "河坊街", 1),
    (30.2428, 120.1010, "灵隐寺", 1),
    (30.2460, 120.1820, "杭州站", 1),
    (30.2630, 120.1425, "黄龙", 1),
    (30.2800, 120.1400, "文三路", 2),
    (30.2600, 120.1500, "天目山路", 2),
    (30.2650, 120.1200, "古翠路", 2),
    (30.2650, 120.1400, "学院路", 2),
    (30.2550, 120.1650, "湖滨", 1),
    (30.2500, 120.1600, "南山路", 2),
]


def font_path():
    for p in (
        Path(r"C:\Windows\Fonts\msyh.ttc"),
        Path(r"C:\Windows\Fonts\msyhbd.ttc"),
        Path(r"C:\Windows\Fonts\simhei.ttf"),
        Path("/usr/share/fonts/truetype/wqy/wqy-microhei.ttc"),
    ):
        if p.exists():
            return str(p)
    return None


def latlon_to_tile(lat, lon, z):
    n = 2**z
    x = (lon + 180.0) / 360.0 * n
    lat_rad = math.radians(lat)
    y = (1.0 - math.log(math.tan(lat_rad) + 1.0 / math.cos(lat_rad)) / math.pi) / 2.0 * n
    return x, y


def latlon_to_pixel(lat, lon, z, tx, ty):
    x, y = latlon_to_tile(lat, lon, z)
    return (x - tx) * SIZE, (y - ty) * SIZE


def load_font(size):
    fp = font_path()
    if fp:
        try:
            return ImageFont.truetype(fp, size=size, index=0)
        except Exception:
            try:
                return ImageFont.truetype(fp, size=size)
            except Exception:
                pass
    return ImageFont.load_default()


def draw_label(draw, x, y, text, font, fill=C_LABEL):
    if x < -40 or y < -20 or x > SIZE + 40 or y > SIZE + 20:
        return
    # halo
    for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2), (-1, -1), (1, 1), (-1, 1), (1, -1)):
        draw.text((x + dx, y + dy), text, font=font, fill=C_HALO)
    draw.text((x, y), text, font=font, fill=fill)


def draw_tile(z, tx, ty, fonts):
    img = Image.new("RGB", (SIZE, SIZE), C_LAND)
    draw = ImageDraw.Draw(img)
    seed = (z * 73856093) ^ (tx * 19349663) ^ (ty * 83492791)

    # parks / water / blocks
    for i in range(5):
        px = ((seed >> (i * 3)) & 0xFF) % (SIZE - 50)
        py = ((seed >> (i * 5)) & 0xFF) % (SIZE - 50)
        w = 36 + ((seed >> (i * 2)) & 0x3F)
        h = 28 + ((seed >> (i * 4)) & 0x3F)
        kind = (seed >> (i * 7)) & 3
        color = C_PARK if kind == 0 else (C_WATER if kind == 1 else C_BLOCK)
        if kind == 1:
            draw.ellipse([px, py, px + w, py + h], fill=color)
        else:
            draw.rounded_rectangle([px, py, px + w, py + h], radius=6, fill=color)

    # road network
    for i in range(3):
        primary = i == 0
        edge = C_ROAD_P_EDGE if primary else C_ROAD_M_EDGE
        fill = C_ROAD_P if primary else C_ROAD_M
        ew, fw = (16, 10) if primary else (10, 6)
        if ((tx + ty + i) % 2) == 0:
            y = 40 + i * 70 + ((seed >> i) & 31)
            draw.line([(0, y), (SIZE, y)], fill=edge, width=ew)
            draw.line([(0, y), (SIZE, y)], fill=fill, width=fw)
        else:
            x = 40 + i * 70 + ((seed >> (i + 3)) & 31)
            draw.line([(x, 0), (x, SIZE)], fill=edge, width=ew)
            draw.line([(x, 0), (x, SIZE)], fill=fill, width=fw)

    # diagonal connectors
    if (tx * 3 + ty) % 4 == 0:
        draw.line([(0, 40), (SIZE, SIZE - 40)], fill=C_ROAD_M_EDGE, width=8)
        draw.line([(0, 40), (SIZE, SIZE - 40)], fill=C_ROAD_M, width=5)

    # place labels — larger at higher zoom
    base = {12: 13, 13: 15, 14: 18, 15: 22, 16: 26}[z]
    for lat, lon, name, tier in POIS:
        if z < 13 and tier >= 2:
            continue
        if z < 14 and tier >= 2:
            continue
        px, py = latlon_to_pixel(lat, lon, z, tx, ty)
        if px < -20 or py < -20 or px > SIZE + 20 or py > SIZE + 20:
            continue
        size = base if tier <= 1 else max(14, base - 4)
        if tier == 0:
            size = base + 4
        font = fonts[size] if size in fonts else load_font(size)
        # pill background like Amap
        tw, th = draw.textbbox((0, 0), name, font=font)[2:]
        bx, by = px - tw / 2 - 6, py - th - 10
        draw.rounded_rectangle([bx, by, bx + tw + 12, by + th + 8], radius=8, fill=(255, 255, 255, 230))
        draw_label(draw, bx + 6, by + 3, name, font, fill=(33, 33, 33) if tier else (0, 120, 80))
        # poi dot
        r = 5 if tier else 7
        draw.ellipse([px - r, py - r, px + r, py + r], fill=(0, 160, 233) if tier else (0, 170, 90))
        draw.ellipse([px - r, py - r, px + r, py + r], outline=(255, 255, 255), width=2)

    return img


def main():
    fonts = {}
    for s in range(12, 32):
        fonts[s] = load_font(s)
    count = 0
    for z in ZOOMS:
        cx, cy = latlon_to_tile(CENTER_LAT, CENTER_LON, z)
        tx0, ty0 = int(cx), int(cy)
        r = RADIUS[z]
        for x in range(tx0 - r, tx0 + r + 1):
            for y in range(ty0 - r, ty0 + r + 1):
                out = ROOT / str(z) / str(x) / f"{y}.png"
                out.parent.mkdir(parents=True, exist_ok=True)
                draw_tile(z, x, y, fonts).save(out, optimize=True)
                count += 1
    print(f"wrote {count} amap-style tiles -> {ROOT}")


if __name__ == "__main__":
    main()
