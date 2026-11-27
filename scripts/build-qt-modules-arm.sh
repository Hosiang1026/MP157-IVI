#!/bin/bash
set -eux
ROOT=${HOME}/mp157-dev
. "$ROOT/env-mp157.sh"
SYSROOT=$(cat "$ROOT/sdk/sysroot.txt")
QT_HOST=$ROOT/qt-host/6.8.3/gcc_64
QT_ARM=$ROOT/qt-arm/6.8.3
QT_VER=6.8.3
JOBS=$(nproc)
export PATH=$HOME/.local/bin:$QT_HOST/bin:$PATH
LOG=$ROOT/logs/qt-arm-build.log
exec > >(tee -a "$LOG") 2>&1

echo "[qt-arm] configure qtshadertools $(date -Iseconds)"
rm -rf "$ROOT/build/qtshadertools-arm"
cmake -S "$ROOT/src/qtshadertools-${QT_VER}" -B "$ROOT/build/qtshadertools-arm" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$ROOT/sdk/toolchain-armv7.cmake" \
  -DQT_HOST_PATH="$QT_HOST" \
  -DCMAKE_INSTALL_PREFIX="$QT_ARM" \
  -DCMAKE_BUILD_TYPE=Release \
  -DQT_BUILD_EXAMPLES=OFF \
  -DQT_BUILD_TESTS=OFF \
  -DQT_GENERATE_SBOM=OFF \
  -DCMAKE_PREFIX_PATH="$QT_ARM;$SYSROOT/usr" \
  -DCMAKE_FIND_ROOT_PATH="$SYSROOT;$QT_ARM" \
  -DQt6_DIR="$QT_ARM/lib/cmake/Qt6" \
  -DCMAKE_SHARED_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib" \
  -DCMAKE_MODULE_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib" \
  -DCMAKE_EXE_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib"
cmake --build "$ROOT/build/qtshadertools-arm" -j"$JOBS"
cmake --install "$ROOT/build/qtshadertools-arm"

echo "[qt-arm] configure qtdeclarative"
rm -rf "$ROOT/build/qtdeclarative-arm"
cmake -S "$ROOT/src/qtdeclarative-${QT_VER}" -B "$ROOT/build/qtdeclarative-arm" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$ROOT/sdk/toolchain-armv7.cmake" \
  -DQT_HOST_PATH="$QT_HOST" \
  -DCMAKE_INSTALL_PREFIX="$QT_ARM" \
  -DCMAKE_BUILD_TYPE=Release \
  -DQT_BUILD_EXAMPLES=OFF \
  -DQT_BUILD_TESTS=OFF \
  -DQT_GENERATE_SBOM=OFF \
  -DCMAKE_PREFIX_PATH="$QT_ARM;$SYSROOT/usr" \
  -DCMAKE_FIND_ROOT_PATH="$SYSROOT;$QT_ARM" \
  -DQt6_DIR="$QT_ARM/lib/cmake/Qt6" \
  -DCMAKE_SHARED_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib" \
  -DCMAKE_MODULE_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib" \
  -DCMAKE_EXE_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib" \
  -DFEATURE_qml_network=ON \
  -DFEATURE_quickcontrols2=ON
cmake --build "$ROOT/build/qtdeclarative-arm" -j"$JOBS"
cmake --install "$ROOT/build/qtdeclarative-arm"

test -f "$QT_ARM/plugins/egldeviceintegrations/libqeglfs-viv-integration.so"
test -f "$QT_ARM/lib/cmake/Qt6Quick/Qt6QuickConfig.cmake"
echo "[qt-arm] done: $QT_ARM"
ls "$QT_ARM/plugins/platforms"
ls "$QT_ARM/plugins/egldeviceintegrations"
