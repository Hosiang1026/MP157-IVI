#!/bin/bash
set -eux
export PATH="$HOME/.local/bin:$PATH"
ROOT=$HOME/mp157-dev
LOG=$ROOT/logs/qt-arm-build.log
exec > >(tee -a "$LOG") 2>&1
echo "[qt-arm] continue qtbase $(date -Iseconds)"
cmake --build "$ROOT/build/qtbase-arm" -j"$(nproc)"
cmake --install "$ROOT/build/qtbase-arm"
echo "[qt-arm] qtbase installed"
