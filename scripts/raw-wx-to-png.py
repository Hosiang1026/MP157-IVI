from pathlib import Path
import struct
import zlib

src = Path(r"d:\Github\MP157-IVI\tmp-wx-fx")
w, h, bpp = map(int, (src / "meta.txt").read_text().split())


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


for rawp in sorted(src.glob("*.raw")):
    raw = rawp.read_bytes()
    rows = []
    if bpp == 16:
        for y in range(h):
            row = bytearray(b"\x00")
            off = y * w * 2
            for x in range(w):
                v = raw[off + x * 2] | (raw[off + x * 2 + 1] << 8)
                row += bytes((((v >> 11) & 31) * 255 // 31, ((v >> 5) & 63) * 255 // 63, (v & 31) * 255 // 31))
            rows.append(bytes(row))
    else:
        for y in range(h):
            row = bytearray(b"\x00")
            off = y * w * 4
            for x in range(w):
                i = off + x * 4
                row += bytes((raw[i + 2], raw[i + 1], raw[i]))
            rows.append(bytes(row))
    img = b"".join(rows)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(img, 3))
        + chunk(b"IEND", b"")
    )
    rawp.with_suffix(".png").write_bytes(png)
    print(rawp.stem)
