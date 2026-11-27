#!/usr/bin/env python3
import sqlite3
import sys
from pathlib import Path


def main() -> int:
    root = Path(__file__).resolve().parent
    tiles = Path(sys.argv[1]) if len(sys.argv) > 1 else root.parent / "assets" / "maps" / "tiles"
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else root / "map" / "hangzhou.mbtiles"
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.exists():
        out.unlink()

    conn = sqlite3.connect(str(out))
    cur = conn.cursor()
    cur.executescript(
        """
        CREATE TABLE metadata (name text, value text);
        CREATE TABLE tiles (
          zoom_level integer,
          tile_column integer,
          tile_row integer,
          tile_data blob
        );
        CREATE UNIQUE INDEX tile_index ON tiles (zoom_level, tile_column, tile_row);
        """
    )

    count = 0
    min_z = 99
    max_z = 0
    for zdir in sorted(tiles.iterdir()):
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
                data = png.read_bytes()
                cur.execute(
                    "INSERT INTO tiles VALUES (?,?,?,?)",
                    (z, x, tms_y, data),
                )
                count += 1

    meta = {
        "name": "hangzhou-local",
        "format": "png",
        "type": "baselayer",
        "version": "1.0",
        "description": "MP157-IVI local Hangzhou tiles",
        "minzoom": str(min_z if count else 0),
        "maxzoom": str(max_z if count else 0),
        "bounds": "120.10,30.24,120.20,30.29",
        "center": "120.1425,30.2630,14",
        "attribution": "Local demo tiles",
    }
    cur.executemany("INSERT INTO metadata VALUES (?,?)", meta.items())
    conn.commit()
    conn.close()
    print(f"wrote {count} tiles -> {out}")
    return 0 if count else 1


if __name__ == "__main__":
    raise SystemExit(main())
