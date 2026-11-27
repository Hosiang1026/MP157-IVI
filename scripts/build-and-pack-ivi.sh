#!/bin/bash
set -eux
ROOT=${HOME}/mp157-dev
PROJ=/mnt/d/Github/MP157-IVI
. "$ROOT/env-mp157.sh"
export PATH=$HOME/.local/bin:$PATH
export IVI_QT6_DIR=$ROOT/qt-arm/6.8.3
export QT_HOST_PATH=$ROOT/qt-host/6.8.3/gcc_64
export IVI_BUILD_DIR=$ROOT/build/ivi
export IVI_STAGE_DIR=$ROOT/dist/mp157-ivi
export IVI_BUNDLE=$ROOT/dist/mp157-ivi.tar.gz
export IVI_PROJ=$PROJ
# ensure glibc .so links remain valid
bash "$PROJ/scripts/fix-sysroot-shlibs.sh"
rm -rf "$IVI_BUILD_DIR"
sh "$PROJ/scripts/build-mp157.sh"
sh "$PROJ/scripts/pack-mp157.sh"
ls -lh "$IVI_BUNDLE"
file "$IVI_BUILD_DIR/src/shell/ivi-shell" || file "$IVI_BUILD_DIR/ivi-shell"
