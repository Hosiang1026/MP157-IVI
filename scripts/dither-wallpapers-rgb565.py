from pathlib import Path
from PIL import Image
import numpy as np

BAYER8 = np.array(
    [
        [0, 48, 12, 60, 3, 51, 15, 63],
        [32, 16, 44, 28, 35, 19, 47, 31],
        [8, 56, 4, 52, 11, 59, 7, 55],
        [40, 24, 36, 20, 43, 27, 39, 23],
        [2, 50, 14, 62, 1, 49, 13, 61],
        [34, 18, 46, 30, 33, 17, 45, 29],
        [10, 58, 6, 54, 9, 57, 5, 53],
        [42, 26, 38, 22, 41, 25, 37, 21],
    ],
    dtype=np.float32,
)
BAYER8 = (BAYER8 + 0.5) / 64.0 - 0.5


def dither_rgb565(im: Image.Image) -> Image.Image:
    arr = np.asarray(im.convert("RGB"), dtype=np.float32)
    h, w, _ = arr.shape
    thr = np.tile(BAYER8, ((h + 7) // 8, (w + 7) // 8))[:h, :w]
    # channel steps: R/B 8→5 (step 8.225), G 8→6 (step 4.047)
    out = np.empty_like(arr)
    out[..., 0] = np.clip(np.floor((arr[..., 0] / 255.0 + thr * (1.0 / 31.0)) * 31.0 + 1e-6), 0, 31) * (255.0 / 31.0)
    out[..., 1] = np.clip(np.floor((arr[..., 1] / 255.0 + thr * (1.0 / 63.0)) * 63.0 + 1e-6), 0, 63) * (255.0 / 63.0)
    out[..., 2] = np.clip(np.floor((arr[..., 2] / 255.0 + thr * (1.0 / 31.0)) * 31.0 + 1e-6), 0, 31) * (255.0 / 31.0)
    return Image.fromarray(out.astype(np.uint8), "RGB")


def main():
    root = Path(__file__).resolve().parents[1] / "assets" / "wallpapers"
    files = sorted(list(root.glob("*.jpg")) + list(root.glob("*.png")))
    for p in files:
        im = Image.open(p).convert("RGB")
        before = p.stat().st_size
        out = dither_rgb565(im)
        if p.suffix.lower() == ".png":
            out.save(p, "PNG", optimize=True)
        else:
            out.save(p, "JPEG", quality=95, optimize=True, subsampling=0)
        print(p.name, before, "->", p.stat().st_size)


if __name__ == "__main__":
    main()
