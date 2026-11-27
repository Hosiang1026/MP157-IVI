from pathlib import Path
try:
    from PIL import Image, ImageFilter
except Exception as e:
    print("no_pil", e)
    raise SystemExit(1)

# 面板固定 RGB565：压缩后务必再跑 dither-wallpapers-rgb565.py

root = Path(__file__).resolve().parents[1] / "assets" / "wallpapers"
TW, TH = 1024, 600
files = sorted(list(root.glob("*.jpg")) + list(root.glob("*.png")))
for p in files:
    im = Image.open(p).convert("RGB")
    w, h = im.size
    before = p.stat().st_size
    scale = max(TW / w, TH / h)
    rw, rh = int(round(w * scale)), int(round(h * scale))
    if (rw, rh) != (w, h):
        im = im.resize((rw, rh), Image.Resampling.LANCZOS)
    x = max(0, (im.width - TW) // 2)
    y = max(0, (im.height - TH) // 2)
    im = im.crop((x, y, x + TW, y + TH))
    g = im.convert("L")
    px = list(g.getdata())
    diffs = []
    for yy in range(0, TH, 8):
        row = px[yy * TW:(yy + 1) * TW]
        for xx in range(0, TW - 1, 8):
            diffs.append(abs(row[xx] - row[xx + 1]))
    sharp = sum(diffs) / len(diffs)
    if sharp < 4.0:
        im = im.filter(ImageFilter.UnsharpMask(radius=1.2, percent=80, threshold=2))
    if p.suffix.lower() == ".png":
        im.save(p, "PNG", optimize=True)
    else:
        im.save(p, "JPEG", quality=95, optimize=True, subsampling=0)
    print(p.name, before, "->", p.stat().st_size, im.size, f"sharp={sharp:.2f}")
