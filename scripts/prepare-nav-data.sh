#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAP="$ROOT/nas-map"
OSRM_DIR="$MAP/osrm"
PBF_URL="${PBF_URL:-https://download.geofabrik.de/asia/china/zhejiang-latest.osm.pbf}"
NAME="$(basename "$PBF_URL" .osm.pbf)"
PBF="$OSRM_DIR/${NAME}.osm.pbf"

mkdir -p "$OSRM_DIR" "$MAP/map" "$MAP/photon"
cd "$OSRM_DIR"

if [[ ! -f "$PBF" ]]; then
  echo "download $PBF_URL"
  curl -L --fail -o "$PBF" "$PBF_URL"
fi

docker pull ghcr.io/project-osrm/osrm-backend:latest
docker run --rm -v "$OSRM_DIR:/data" ghcr.io/project-osrm/osrm-backend:latest \
  osrm-extract -p /opt/car.lua "/data/${NAME}.osm.pbf"
docker run --rm -v "$OSRM_DIR:/data" ghcr.io/project-osrm/osrm-backend:latest \
  osrm-partition "/data/${NAME}.osrm"
docker run --rm -v "$OSRM_DIR:/data" ghcr.io/project-osrm/osrm-backend:latest \
  osrm-customize "/data/${NAME}.osrm"

echo "OSRM ready: $OSRM_DIR/${NAME}.osrm"
echo "put *.mbtiles into $MAP/map/"
echo "put Photon index into $MAP/photon/ then: scripts/start-nav-stack.ps1"
