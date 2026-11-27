#!/usr/bin/env python3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "deploy" / "skoda-early.rgb565"
W, H = 1024, 600
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_bytes(b"\x00" * (W * H * 2))
print(OUT, W * H * 2)
