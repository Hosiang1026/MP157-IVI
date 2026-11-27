#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NAS="$ROOT/nas-map"
OSRM_DIR="$NAS/osrm"
MAP_DIR="$NAS/map"
BIND_IP="${BIND_IP:-0.0.0.0}"
PBF="$OSRM_DIR/zhejiang-latest.osm.pbf"
OSRM="$OSRM_DIR/zhejiang-latest.osrm"
MBTILES="$MAP_DIR/hangzhou.mbtiles"

mkdir -p "$OSRM_DIR" "$MAP_DIR"

if [[ ! -f "$MBTILES" ]]; then
  echo "build local hangzhou mbtiles"
  python3 "$NAS/make_mbtiles.py" "$ROOT/assets/maps/tiles" "$MBTILES" || \
    python "$NAS/make_mbtiles.py" "$ROOT/assets/maps/tiles" "$MBTILES"
fi

if [[ ! -f "$PBF" ]]; then
  echo "MISSING: $PBF"
  echo "download https://download.geofabrik.de/asia/china/zhejiang-latest.osm.pbf"
  echo "place it at the path above, then re-run"
  exit 2
fi

if [[ ! -f "$OSRM" ]]; then
  echo "OSRM extract/partition/customize"
  docker pull ghcr.io/project-osrm/osrm-backend:latest
  docker run --rm -v "$OSRM_DIR:/data" ghcr.io/project-osrm/osrm-backend:latest \
    osrm-extract -p /opt/car.lua /data/zhejiang-latest.osm.pbf
  docker run --rm -v "$OSRM_DIR:/data" ghcr.io/project-osrm/osrm-backend:latest \
    osrm-partition /data/zhejiang-latest.osrm
  docker run --rm -v "$OSRM_DIR:/data" ghcr.io/project-osrm/osrm-backend:latest \
    osrm-customize /data/zhejiang-latest.osrm
fi

docker rm -f ivi-tileserver ivi-osrm ivi-photon >/dev/null 2>&1 || true

docker run -d --name ivi-tileserver --restart unless-stopped \
  -p "${BIND_IP}:8080:8080" \
  -v "$MAP_DIR:/data" \
  maptiler/tileserver-gl:latest \
  --file /data/hangzhou.mbtiles

docker run -d --name ivi-osrm --restart unless-stopped \
  -p "${BIND_IP}:5000:5000" \
  -v "$OSRM_DIR:/data" \
  ghcr.io/project-osrm/osrm-backend:latest \
  osrm-routed --algorithm mld /data/zhejiang-latest.osrm

docker run -d --name ivi-photon --restart unless-stopped \
  -p "${BIND_IP}:2322:2322" \
  -v "$NAS:/work" -w /work \
  python:3.12-slim-bookworm \
  python photon_stub.py

sleep 3
docker ps --filter name=ivi-
echo "tile  : http://127.0.0.1:8080/data/hangzhou/{z}/{x}/{y}.png"
echo "osrm  : http://127.0.0.1:5000"
echo "photon: http://127.0.0.1:2322"
curl -sI "http://127.0.0.1:8080/data/hangzhou/14/13659/6745.png" | head -5 || true
curl -s "http://127.0.0.1:5000/route/v1/driving/120.1425,30.2630;120.1551,30.2741?overview=false" | head -c 300 || true
echo
curl -s "http://127.0.0.1:2322/api?q=%E8%A5%BF%E6%B9%96&limit=2" || true
echo
