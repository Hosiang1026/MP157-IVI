#!/usr/bin/env python3
import struct, sys, zlib
from pathlib import Path

def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

def convert(raw_path, png_path):
    data = raw_path.read_bytes()
    w, h, bpp = struct.unpack_from("<III", data, 0)
    raw = data[12:]
    rgb = bytearray()
    if bpp == 16:
        for i in range(0, len(raw), 2):
            v = raw[i] | (raw[i + 1] << 8)
            rgb.extend((((v >> 11) & 0x1F) * 255 // 31,
                        ((v >> 5) & 0x3F) * 255 // 63,
                        (v & 0x1F) * 255 // 31))
    else:
        for i in range(0, len(raw), 4):
            b, g, r = raw[i], raw[i + 1], raw[i + 2]
            rgb.extend((r, g, b))
    img = b"".join(b"\x00" + bytes(rgb[y * w * 3:(y + 1) * w * 3]) for y in range(h))
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(img, 3))
           + chunk(b"IEND", b""))
    png_path.write_bytes(png)

def main():
    src = Path(sys.argv[1])
    dst = Path(sys.argv[2])
    dst.mkdir(parents=True, exist_ok=True)
    for raw in sorted(src.glob("*.raw")):
        convert(raw, dst / (raw.stem + ".png"))
        print(raw.name)

if __name__ == "__main__":
    main()
