import struct, zlib, sys
from pathlib import Path

def convert(src: Path, dst: Path, w=1024, h=600):
    raw = src.read_bytes()
    need = w * h * 2
    raw = raw[:need]
    rgb = bytearray(w * h * 3)
    j = 0
    for i in range(0, len(raw), 2):
        v = raw[i] | (raw[i + 1] << 8)
        rgb[j] = ((v >> 11) & 0x1F) * 255 // 31
        rgb[j + 1] = ((v >> 5) & 0x3F) * 255 // 63
        rgb[j + 2] = (v & 0x1F) * 255 // 31
        j += 3
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    img = b"".join(b"\x00" + bytes(rgb[y * w * 3:(y + 1) * w * 3]) for y in range(h))
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(img, 3)) + chunk(b"IEND", b"")
    dst.write_bytes(png)
    # stats
    black = green = 0
    for y in range(0, h, 8):
        for x in range(0, w, 8):
            o = (y * w + x) * 3
            r, g, b = rgb[o], rgb[o + 1], rgb[o + 2]
            if r < 20 and g < 20 and b < 20:
                black += 1
            if g > 80 and g > r + 25 and g > b + 25:
                green += 1
    print(src.name, "black", black, "green", green, "->", dst.name)

if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else r"d:\Github\MP157-IVI\out\boot-splash")
    for p in sorted(out.glob("boot-splash-*.rgb565")):
        convert(p, out / (p.stem + ".png"))
    for p in sorted(out.glob("0*.rgb565")):
        convert(p, out / (p.stem + ".png"))
