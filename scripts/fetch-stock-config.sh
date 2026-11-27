#!/bin/bash
# 板子起来后拉 /proc/config.gz，供 build-hdmi-kernel.sh 使用
set -euo pipefail
BOARD=${IVI_BOARD_HOST:-169.254.171.210}
BIND=${IVI_BIND:-169.254.126.224}
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
OUT=$ROOT/out/hdmi-fix
mkdir -p "$OUT"
ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12 \
  "root@$BOARD" "zcat /proc/config.gz" >"$OUT/stock.config"
grep -E "CONFIG_DRM_SII902X|CONFIG_DRM_BRIDGE=|CONFIG_LOCALVERSION" "$OUT/stock.config" || true
wc -l "$OUT/stock.config"
echo "OK $OUT/stock.config"
