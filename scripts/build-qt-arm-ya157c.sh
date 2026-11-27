#!/bin/sh
set -eu

ROOT=${IVI_WSL_ROOT:-$HOME/mp157-dev}
PROJ=${IVI_PROJ:-/mnt/d/Github/MP157-IVI}
QT_VER=${IVI_QT_VER:-6.8.3}
JOBS=${IVI_JOBS:-$(nproc 2>/dev/null || echo 4)}
QT_HOST=$ROOT/qt-host/${QT_VER}/gcc_64
QT_ARM=$ROOT/qt-arm/${QT_VER}
SRC=$ROOT/src

log() { printf '[qt-arm] %s\n' "$*"; }

[ -x "$QT_HOST/bin/qt-cmake" ] || { log "host Qt missing"; exit 1; }

sh "$PROJ/scripts/setup-wsl-mp157.sh" bootlin
# shellcheck disable=SC1090
. "$ROOT/env-mp157.sh"
export PATH="$QT_HOST/bin:$PATH"
TC=${CMAKE_TOOLCHAIN_FILE:-$ROOT/sdk/toolchain-armv7.cmake}
SYSROOT=$(cat "$ROOT/sdk/sysroot.txt")

if [ -f "$QT_ARM/plugins/egldeviceintegrations/libqeglfs-viv-integration.so" ] \
  && [ -f "$QT_ARM/lib/cmake/Qt6Quick/Qt6QuickConfig.cmake" ]; then
  log "ARM Qt eglfs_viv already ready"
  exit 0
fi

rm -rf "$QT_ARM" "$ROOT/build/qtbase-arm" "$ROOT/build/qtshadertools-arm" "$ROOT/build/qtdeclarative-arm"
mkdir -p "$QT_ARM" "$ROOT/build"

export PATH="$HOME/.local/bin:$PATH"
command -v ninja >/dev/null || python3 -m pip install --user --break-system-packages -q ninja

COMMON="-G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=$TC \
  -DQT_HOST_PATH=$QT_HOST \
  -DCMAKE_INSTALL_PREFIX=$QT_ARM \
  -DCMAKE_BUILD_TYPE=Release \
  -DQT_BUILD_EXAMPLES=OFF \
  -DQT_BUILD_TESTS=OFF \
  -DQT_GENERATE_SBOM=OFF \
  -DFEATURE_system_zlib=OFF \
  -DINPUT_opengl=es2"

log "configure qtbase"
rm -rf "$ROOT/build/qtbase-arm"
cmake -S "$SRC/qtbase-${QT_VER}" -B "$ROOT/build/qtbase-arm" \
  $COMMON \
  -DFEATURE_opengles2=ON \
  -DFEATURE_egl=ON \
  -DFEATURE_eglfs=ON \
  -DFEATURE_eglfs_viv=ON \
  -DFEATURE_kms=OFF \
  -DFEATURE_gbm=OFF \
  -DFEATURE_eglfs_gbm=OFF \
  -DFEATURE_linuxfb=OFF \
  -DFEATURE_xcb=OFF \
  -DFEATURE_wayland=OFF \
  -DFEATURE_dbus=OFF \
  -DFEATURE_sql=OFF \
  -DFEATURE_printsupport=OFF \
  -DFEATURE_cups=OFF \
  -DFEATURE_glib=OFF \
  -DFEATURE_icu=OFF \
  -DFEATURE_libudev=OFF \
  -DFEATURE_evdev=ON \
  -DFEATURE_tslib=OFF \
  -DCMAKE_PREFIX_PATH="$SYSROOT/usr" \
  -DCMAKE_FIND_ROOT_PATH="$SYSROOT;$SYSROOT/usr" \
  -DCMAKE_CXX_FLAGS="-I$SYSROOT/usr/include -DEGL_API_FB -DLINUX" \
  -DCMAKE_C_FLAGS="-I$SYSROOT/usr/include -DEGL_API_FB -DLINUX" \
  -DCMAKE_EXE_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib" \
  -DCMAKE_SHARED_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib" \
  -DCMAKE_MODULE_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib"

log "build qtbase -j$JOBS"
cmake --build "$ROOT/build/qtbase-arm" -j"$JOBS"
cmake --install "$ROOT/build/qtbase-arm"

log "configure qtshadertools"
cmake -S "$SRC/qtshadertools-${QT_VER}" -B "$ROOT/build/qtshadertools-arm" \
  $COMMON \
  -DCMAKE_PREFIX_PATH="$QT_ARM;$SYSROOT/usr"
cmake --build "$ROOT/build/qtshadertools-arm" -j"$JOBS"
cmake --install "$ROOT/build/qtshadertools-arm"

log "configure qtdeclarative"
cmake -S "$SRC/qtdeclarative-${QT_VER}" -B "$ROOT/build/qtdeclarative-arm" \
  $COMMON \
  -DCMAKE_PREFIX_PATH="$QT_ARM;$SYSROOT/usr" \
  -DFEATURE_qml_network=ON \
  -DFEATURE_quickcontrols2=ON
cmake --build "$ROOT/build/qtdeclarative-arm" -j"$JOBS"
cmake --install "$ROOT/build/qtdeclarative-arm"

test -f "$QT_ARM/plugins/egldeviceintegrations/libqeglfs-viv-integration.so"
test -f "$QT_ARM/lib/cmake/Qt6Quick/Qt6QuickConfig.cmake"
log "done: $QT_ARM"
ls "$QT_ARM/plugins/platforms"
ls "$QT_ARM/plugins/egldeviceintegrations"
