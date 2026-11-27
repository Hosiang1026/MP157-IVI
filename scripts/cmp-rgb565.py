from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "out/swipe-test")
W, H = 1024, 600


def load(p: Path) -> bytes:
    raw = p.read_bytes()
    assert len(raw) == W * H * 2, (p, len(raw))
    out = bytearray(W * H * 3)
    j = 0
    for i in range(0, len(raw), 2):
        v = raw[i] | (raw[i + 1] << 8)
        r = (v >> 11) & 0x1F
        g = (v >> 5) & 0x3F
        b = v & 0x1F
        out[j] = r * 255 // 31
        out[j + 1] = g * 255 // 63
        out[j + 2] = b * 255 // 31
        j += 3
    return bytes(out)


def avg(rgb: bytes):
    n = W * H
    s = [0, 0, 0]
    for i in range(0, len(rgb), 3):
        s[0] += rgb[i]
        s[1] += rgb[i + 1]
        s[2] += rgb[i + 2]
    return tuple(x / n for x in s)


def diff(a: bytes, b: bytes) -> float:
    d = 0
    n = 0
    step = 3 * 16
    for i in range(0, min(len(a), len(b)), step):
        d += abs(a[i] - b[i]) + abs(a[i + 1] - b[i + 1]) + abs(a[i + 2] - b[i + 2])
        n += 1
    return d / max(1, n)


def to_ppm(rgb: bytes, path: Path):
    path.write_bytes(f"P6\n{W} {H}\n255\n".encode() + rgb)


files = sorted(root.glob("*.rgb565"))
print("files", [f.name for f in files])
imgs = {}
for f in files:
    rgb = load(f)
    imgs[f.stem] = rgb
    to_ppm(rgb, root / (f.stem + ".ppm"))
    print(f.stem, "avg", tuple(round(x, 1) for x in avg(rgb)))

pairs = [
    ("home0", "page1"),
    ("page1", "page2"),
    ("page2", "page1b"),
    ("page1b", "home1"),
    ("home0", "home1"),
    ("page1", "page1c"),
]
for a, b in pairs:
    if a in imgs and b in imgs:
        print(f"diff {a}->{b}", round(diff(imgs[a], imgs[b]), 2))
