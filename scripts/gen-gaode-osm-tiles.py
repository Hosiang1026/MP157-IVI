#!/usr/bin/env python3
"""Render Gaode-like raster tiles from real OSM geometry (Hangzhou)."""
from __future__ import annotations

import json
import math
import sqlite3
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
TILE_DIR = ROOT / "assets" / "maps" / "tiles"
MBTILES = ROOT / "nas-map" / "map" / "hangzhou.mbtiles"
CACHE = ROOT / "nas-map" / "map" / "hangzhou-overpass.json"
FONT_CANDIDATES = [
    Path(r"C:\Windows\Fonts\msyh.ttc"),
    Path(r"C:\Windows\Fonts\simhei.ttf"),
    Path("/usr/share/fonts/truetype/wqy/wqy-microhei.ttc"),
    Path("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"),
]

# Hangzhou urban bbox
SOUTH, WEST, NORTH, EAST = 30.20, 120.08, 30.32, 120.22
CENTER_LAT, CENTER_LON = 30.2630, 120.1425
ZOOMS = (12, 13, 14, 15, 16)
RADIUS = {12: 3, 13: 4, 14: 5, 15: 6, 16: 7}
SIZE = 256

# Gaode daylight palette
C_LAND = (249, 245, 237)
C_RES = (237, 229, 220)
C_PARK = (193, 229, 173)
C_WATER = (163, 204, 255)
C_BUILD = (232, 224, 213)
C_BUILD_EDGE = (220, 210, 198)
C_MOT_EDGE = (230, 150, 60)
C_MOT = (245, 174, 83)
C_PRI_EDGE = (230, 190, 100)
C_PRI = (255, 229, 159)
C_SEC_EDGE = (210, 205, 198)
C_SEC = (255, 255, 255)
C_RES_ROAD_EDGE = (220, 215, 208)
C_RES_ROAD = (255, 255, 255)
C_PATH = (230, 225, 218)
C_RAIL = (180, 170, 160)
C_LABEL = (70, 70, 70)
C_HALO = (255, 255, 255)
C_POI = (0, 150, 255)

HIGHWAY_STYLE = {
    "motorway": (C_MOT_EDGE, C_MOT, 22, 15),
    "motorway_link": (C_MOT_EDGE, C_MOT, 14, 9),
    "trunk": (C_MOT_EDGE, C_MOT, 20, 14),
    "trunk_link": (C_PRI_EDGE, C_PRI, 12, 8),
    "primary": (C_PRI_EDGE, C_PRI, 17, 12),
    "primary_link": (C_PRI_EDGE, C_PRI, 12, 8),
    "secondary": (C_SEC_EDGE, C_SEC, 13, 9),
    "secondary_link": (C_SEC_EDGE, C_SEC, 10, 6),
    "tertiary": (C_SEC_EDGE, C_SEC, 11, 7),
    "tertiary_link": (C_RES_ROAD_EDGE, C_RES_ROAD, 8, 5),
    "residential": (C_RES_ROAD_EDGE, C_RES_ROAD, 8, 5),
    "living_street": (C_RES_ROAD_EDGE, C_RES_ROAD, 7, 4),
    "unclassified": (C_RES_ROAD_EDGE, C_RES_ROAD, 8, 5),
    "service": (C_RES_ROAD_EDGE, C_RES_ROAD, 5, 3),
    "pedestrian": (C_PATH, C_PATH, 4, 3),
    "footway": (C_PATH, C_PATH, 2, 2),
    "path": (C_PATH, C_PATH, 2, 2),
    "cycleway": (C_PATH, C_PATH, 3, 2),
}


def font_path():
    for p in FONT_CANDIDATES:
        if p.exists():
            return str(p)
    return None


def load_font(size: int):
    fp = font_path()
    if not fp:
        return ImageFont.load_default()
    try:
        return ImageFont.truetype(fp, size=size, index=0)
    except Exception:
        try:
            return ImageFont.truetype(fp, size=size)
        except Exception:
            return ImageFont.load_default()


def latlon_to_world(lat, lon, z):
    n = 2.0**z
    x = (lon + 180.0) / 360.0 * n * SIZE
    lat_rad = math.radians(lat)
    y = (1.0 - math.log(math.tan(lat_rad) + 1.0 / math.cos(lat_rad)) / math.pi) / 2.0 * n * SIZE
    return x, y


def latlon_to_tile(lat, lon, z):
    wx, wy = latlon_to_world(lat, lon, z)
    return wx / SIZE, wy / SIZE


GEOJSON = ROOT / "nas-map" / "map" / "hangzhou.geojson"
OSM_XML = ROOT / "nas-map" / "map" / "hangzhou-urban.osm"


def load_osm_xml_layers():
    import xml.etree.ElementTree as ET

    print(f"parse {OSM_XML}")
    tree = ET.parse(str(OSM_XML))
    root = tree.getroot()
    nodes = {}
    elements = []
    for el in root:
        if el.tag == "node":
            nid = el.attrib.get("id")
            lat = float(el.attrib["lat"])
            lon = float(el.attrib["lon"])
            nodes[nid] = (lat, lon)
            tags = {t.attrib["k"]: t.attrib["v"] for t in el if t.tag == "tag"}
            if tags:
                elements.append({"type": "node", "lat": lat, "lon": lon, "tags": tags})
        elif el.tag == "way":
            tags = {t.attrib["k"]: t.attrib["v"] for t in el if t.tag == "tag"}
            refs = [nd.attrib["ref"] for nd in el if nd.tag == "nd"]
            geometry = []
            for ref in refs:
                if ref in nodes:
                    lat, lon = nodes[ref]
                    geometry.append({"lat": lat, "lon": lon})
            if len(geometry) >= 2:
                elements.append({"type": "way", "tags": tags, "geometry": geometry})
    print(f"osm nodes={len(nodes)} elements={len(elements)}")
    return {"elements": elements}


def load_geojson_layers():
    """Convert osmium geojson export into overpass-like element lists."""
    data = json.loads(GEOJSON.read_text(encoding="utf-8"))
    elements = []
    for feat in data.get("features", []):
        props = feat.get("properties") or {}
        geom = feat.get("geometry") or {}
        gtype = geom.get("type")
        coords = geom.get("coordinates")
        if not coords:
            continue
        tags = {k: v for k, v in props.items() if k not in {"@id", "id"} and v is not None}
        if gtype == "Point":
            lon, lat = coords[0], coords[1]
            elements.append({"type": "node", "lat": lat, "lon": lon, "tags": tags})
        elif gtype == "LineString":
            geometry = [{"lat": c[1], "lon": c[0]} for c in coords]
            elements.append({"type": "way", "tags": tags, "geometry": geometry})
        elif gtype == "Polygon":
            ring = coords[0] if coords else []
            geometry = [{"lat": c[1], "lon": c[0]} for c in ring]
            elements.append({"type": "way", "tags": tags, "geometry": geometry})
        elif gtype == "MultiLineString":
            for line in coords:
                geometry = [{"lat": c[1], "lon": c[0]} for c in line]
                elements.append({"type": "way", "tags": tags, "geometry": geometry})
        elif gtype == "MultiPolygon":
            for poly in coords:
                ring = poly[0] if poly else []
                geometry = [{"lat": c[1], "lon": c[0]} for c in ring]
                elements.append({"type": "way", "tags": tags, "geometry": geometry})
    print(f"geojson features={len(data.get('features', []))} elements={len(elements)}")
    return {"elements": elements}


def fetch_overpass(force=False):
    if OSM_XML.exists() and OSM_XML.stat().st_size > 10000 and not force:
        print(f"using {OSM_XML}")
        return load_osm_xml_layers()
    if GEOJSON.exists() and GEOJSON.stat().st_size > 10000 and not force:
        print(f"using {GEOJSON}")
        return load_geojson_layers()
    if CACHE.exists() and CACHE.stat().st_size > 10000 and not force:
        print(f"cache {CACHE}")
        return json.loads(CACHE.read_text(encoding="utf-8"))

    query = f"""
[out:json][timeout:180];
(
  way["highway"]({SOUTH},{WEST},{NORTH},{EAST});
  way["natural"="water"]({SOUTH},{WEST},{NORTH},{EAST});
  way["waterway"="riverbank"]({SOUTH},{WEST},{NORTH},{EAST});
  way["landuse"~"grass|park|forest|recreation_ground|cemetery|meadow|orchard"]({SOUTH},{WEST},{NORTH},{EAST});
  way["leisure"~"park|garden|golf_course|pitch|playground"]({SOUTH},{WEST},{NORTH},{EAST});
  way["railway"~"rail|subway"]({SOUTH},{WEST},{NORTH},{EAST});
  node["tourism"~"attraction|museum|hotel"]({SOUTH},{WEST},{NORTH},{EAST});
  node["amenity"~"hospital|school|university"]({SOUTH},{WEST},{NORTH},{EAST});
  node["railway"="station"]({SOUTH},{WEST},{NORTH},{EAST});
  node["shop"="mall"]({SOUTH},{WEST},{NORTH},{EAST});
  relation["natural"="water"]({SOUTH},{WEST},{NORTH},{EAST});
);
out body geom;
"""
    endpoints = [
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter",
    ]
    data = urllib.parse.urlencode({"data": query}).encode()
    last_err = None
    ctx = None
    try:
        import ssl

        ctx = ssl._create_unverified_context()
    except Exception:
        ctx = None
    for url in endpoints:
        print(f"overpass {url} ...")
        try:
            req = urllib.request.Request(url, data=data, method="POST")
            req.add_header("User-Agent", "mp157-ivi-tilegen/1.0")
            with urllib.request.urlopen(req, timeout=200, context=ctx) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
            CACHE.parent.mkdir(parents=True, exist_ok=True)
            CACHE.write_text(json.dumps(payload), encoding="utf-8")
            print(f"elements={len(payload.get('elements', []))} -> {CACHE}")
            return payload
        except Exception as e:
            last_err = e
            print(f"fail {e}")
            time.sleep(2)
    if GEOJSON.exists():
        print("fallback geojson")
        return load_geojson_layers()
    raise RuntimeError(f"overpass failed: {last_err}")


def geom_coords(el):
    if "geometry" in el:
        return [(p["lat"], p["lon"]) for p in el["geometry"] if "lat" in p and "lon" in p]
    return []


def classify(payload):
    waters, greens, buildings, roads, rails, pois = [], [], [], [], [], []
    for el in payload.get("elements", []):
        tags = el.get("tags") or {}
        t = el.get("type")
        if t == "node":
            name = tags.get("name") or tags.get("name:zh")
            if name and "lat" in el and "lon" in el:
                pois.append((el["lat"], el["lon"], name))
            continue
        coords = geom_coords(el)
        if len(coords) < 2:
            continue
        if tags.get("natural") == "water" or tags.get("waterway") == "riverbank" or tags.get("water"):
            waters.append(coords)
        elif tags.get("landuse") in {"grass", "park", "forest", "recreation_ground", "cemetery", "meadow", "orchard"} or tags.get("leisure") in {
            "park",
            "garden",
            "golf_course",
            "pitch",
            "playground",
        }:
            greens.append(coords)
        elif "building" in tags:
            if len(buildings) < 25000:
                buildings.append(coords)
        elif tags.get("railway") in {"rail", "subway"}:
            rails.append(coords)
        elif "highway" in tags:
            hw = tags["highway"]
            if hw in HIGHWAY_STYLE:
                name = tags.get("name") or tags.get("name:zh") or ""
                roads.append((hw, coords, name))
    # draw order: lower class first
    order = list(HIGHWAY_STYLE.keys())
    roads.sort(key=lambda r: order.index(r[0]) if r[0] in order else 99)
    print(
        f"water={len(waters)} green={len(greens)} build={len(buildings)} "
        f"road={len(roads)} rail={len(rails)} poi={len(pois)}"
    )
    return waters, greens, buildings, roads, rails, pois


def poly_pixels(coords, z, tx, ty):
    pts = []
    ox, oy = tx * SIZE, ty * SIZE
    for lat, lon in coords:
        wx, wy = latlon_to_world(lat, lon, z)
        pts.append((wx - ox, wy - oy))
    return pts


def visible(pts, pad=40):
    if not pts:
        return False
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return not (max(xs) < -pad or min(xs) > SIZE + pad or max(ys) < -pad or min(ys) > SIZE + pad)


def width_for_zoom(base_w, z):
    # scale road width with zoom
    return max(1, int(round(base_w * (0.55 + (z - 12) * 0.18))))


def poly_pixels_scaled(coords, z, tx, ty, scale):
    pts = []
    ox, oy = tx * SIZE, ty * SIZE
    for lat, lon in coords:
        wx, wy = latlon_to_world(lat, lon, z)
        pts.append(((wx - ox) * scale, (wy - oy) * scale))
    return pts


def draw_tile(z, tx, ty, layers, fonts):
    waters, greens, buildings, roads, rails, pois = layers
    scale = 2
    big = SIZE * scale
    img = Image.new("RGB", (big, big), C_LAND)
    draw = ImageDraw.Draw(img, "RGBA")

    def vis(pts, pad=80):
        if not pts:
            return False
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        return not (max(xs) < -pad or min(xs) > big + pad or max(ys) < -pad or min(ys) > big + pad)

    for coords in greens:
        pts = poly_pixels_scaled(coords, z, tx, ty, scale)
        if len(pts) >= 3 and vis(pts):
            draw.polygon(pts, fill=C_PARK)

    for coords in waters:
        pts = poly_pixels_scaled(coords, z, tx, ty, scale)
        if len(pts) >= 3 and vis(pts):
            draw.polygon(pts, fill=C_WATER)

    if z >= 14:
        for coords in buildings:
            pts = poly_pixels_scaled(coords, z, tx, ty, scale)
            if len(pts) >= 3 and vis(pts, 20):
                draw.polygon(pts, fill=C_BUILD, outline=C_BUILD_EDGE)

    for coords in rails:
        pts = poly_pixels_scaled(coords, z, tx, ty, scale)
        if len(pts) >= 2 and vis(pts):
            draw.line(pts, fill=C_RAIL, width=max(2, width_for_zoom(2, z) * scale))

    for hw, coords, _name in roads:
        edge, fill, ew, fw = HIGHWAY_STYLE[hw]
        if z < 13 and hw in {"service", "footway", "path", "pedestrian", "cycleway"}:
            continue
        if z < 14 and hw in {"footway", "path", "cycleway"}:
            continue
        pts = poly_pixels_scaled(coords, z, tx, ty, scale)
        if len(pts) < 2 or not vis(pts):
            continue
        draw.line(pts, fill=edge, width=max(2, width_for_zoom(ew, z) * scale))
    for hw, coords, _name in roads:
        edge, fill, ew, fw = HIGHWAY_STYLE[hw]
        if z < 13 and hw in {"service", "footway", "path", "pedestrian", "cycleway"}:
            continue
        if z < 14 and hw in {"footway", "path", "cycleway"}:
            continue
        pts = poly_pixels_scaled(coords, z, tx, ty, scale)
        if len(pts) < 2 or not vis(pts):
            continue
        draw.line(pts, fill=fill, width=max(1, width_for_zoom(fw, z) * scale))

    img = img.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    draw = ImageDraw.Draw(img)

    if z >= 15:
        font = fonts.get(13) or load_font(13)
        seen = 0
        for hw, coords, name in roads:
            if not name or hw not in {"primary", "secondary", "tertiary", "trunk", "motorway"}:
                continue
            mid = coords[len(coords) // 2]
            px, py = poly_pixels([mid], z, tx, ty)[0]
            if px < 8 or py < 8 or px > SIZE - 8 or py > SIZE - 8:
                continue
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                draw.text((px + dx, py + dy), name, font=font, fill=C_HALO)
            draw.text((px, py), name, font=font, fill=C_LABEL)
            seen += 1
            if seen >= 4:
                break

    if z >= 15:
        fsize = 13 if z == 15 else 14
        font = fonts.get(fsize) or load_font(fsize)
        placed = []
        for lat, lon, name in pois:
            if len(name) > 10:
                continue
            px, py = poly_pixels([(lat, lon)], z, tx, ty)[0]
            if px < 12 or py < 16 or px > SIZE - 12 or py > SIZE - 8:
                continue
            if any(abs(px - qx) < 46 and abs(py - qy) < 22 for qx, qy in placed):
                continue
            r = 3
            draw.ellipse([px - r, py - r, px + r, py + r], fill=C_POI, outline=(255, 255, 255))
            bbox = draw.textbbox((0, 0), name, font=font)
            tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
            bx, by = px - tw / 2 - 3, py - th - 6
            draw.rounded_rectangle([bx, by, bx + tw + 6, by + th + 3], radius=5, fill=(255, 255, 255))
            draw.text((bx + 3, by + 1), name, font=font, fill=C_LABEL)
            placed.append((px, py))
            if len(placed) >= 8:
                break

    return img


def pack_mbtiles(tile_root: Path, out: Path):
    if out.exists():
        out.unlink()
    out.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(out))
    cur = conn.cursor()
    cur.executescript(
        """
        CREATE TABLE metadata (name text, value text);
        CREATE TABLE tiles (
          zoom_level integer, tile_column integer, tile_row integer, tile_data blob);
        CREATE UNIQUE INDEX tile_index ON tiles (zoom_level, tile_column, tile_row);
        """
    )
    count = 0
    min_z, max_z = 99, 0
    for zdir in sorted(tile_root.iterdir()):
        if not zdir.is_dir() or not zdir.name.isdigit():
            continue
        z = int(zdir.name)
        min_z = min(min_z, z)
        max_z = max(max_z, z)
        for xdir in zdir.iterdir():
            if not xdir.is_dir() or not xdir.name.isdigit():
                continue
            x = int(xdir.name)
            for png in xdir.glob("*.png"):
                y = int(png.stem)
                tms_y = (2**z - 1) - y
                cur.execute("INSERT INTO tiles VALUES (?,?,?,?)", (z, x, tms_y, png.read_bytes()))
                count += 1
    meta = {
        "name": "hangzhou-gaode",
        "format": "png",
        "type": "baselayer",
        "version": "2.0",
        "description": "Gaode-like Hangzhou OSM tiles",
        "minzoom": str(min_z if count else 0),
        "maxzoom": str(max_z if count else 0),
        "bounds": f"{WEST},{SOUTH},{EAST},{NORTH}",
        "center": f"{CENTER_LON},{CENTER_LAT},15",
        "attribution": "© OpenStreetMap",
    }
    cur.executemany("INSERT INTO metadata VALUES (?,?)", meta.items())
    conn.commit()
    conn.close()
    print(f"mbtiles {count} -> {out}")


def main():
    force = "--force" in sys.argv
    payload = fetch_overpass(force=force)
    layers = classify(payload)
    fonts = {s: load_font(s) for s in range(11, 20)}
    # clear old tiles in range
    if TILE_DIR.exists():
        for z in ZOOMS:
            zpath = TILE_DIR / str(z)
            if zpath.exists():
                for p in zpath.rglob("*.png"):
                    p.unlink()
    count = 0
    cx0, cy0 = latlon_to_tile(CENTER_LAT, CENTER_LON, 15)
    print(f"center tile z15 ~ {int(cx0)},{int(cy0)}")
    for z in ZOOMS:
        cx, cy = latlon_to_tile(CENTER_LAT, CENTER_LON, z)
        tx0, ty0 = int(cx), int(cy)
        r = RADIUS[z]
        for x in range(tx0 - r, tx0 + r + 1):
            for y in range(ty0 - r, ty0 + r + 1):
                out = TILE_DIR / str(z) / str(x) / f"{y}.png"
                out.parent.mkdir(parents=True, exist_ok=True)
                draw_tile(z, x, y, layers, fonts).save(out, optimize=True)
                count += 1
        print(f"z{z} done")
    print(f"wrote {count} tiles -> {TILE_DIR}")
    pack_mbtiles(TILE_DIR, MBTILES)


if __name__ == "__main__":
    main()
