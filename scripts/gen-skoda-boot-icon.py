#!/usr/bin/env python3
from pathlib import Path
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src" / "shell" / "skoda-boot-icon.rgba.png"
CUR = ROOT / "src" / "shell" / "skoda-boot-icon.png"
OUT = CUR
PREVIEW = ROOT / "out" / "boot-splash" / "icon-aa-preview.png"
SIZE = 1024
SS = 4
GREEN = (105, 240, 174, 255)

if not SRC.exists():
    Image.open(CUR).convert("RGBA").save(SRC)

src = Image.open(SRC).convert("RGBA")
mask = src.split()[3].point(lambda p: 255 if p > 28 else 0)
hi = SIZE * SS
mask_hi = mask.resize((hi, hi), Image.Resampling.NEAREST)
soft = mask_hi.filter(ImageFilter.GaussianBlur(radius=SS * 1.8))
color = Image.new("RGBA", (hi, hi), GREEN)
clear = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
baked = Image.composite(color, clear, soft)
out = baked.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
out.save(OUT, optimize=True)
PREVIEW.parent.mkdir(parents=True, exist_ok=True)
out.resize((260, 260), Image.Resampling.LANCZOS).convert("RGB").save(PREVIEW)
print(OUT, out.size, out.mode)
