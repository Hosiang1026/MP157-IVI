#!/bin/bash
set -eux
ROOT=${HOME}/mp157-dev
. "$ROOT/env-mp157.sh"
SYSROOT=$(cat "$ROOT/sdk/sysroot.txt")
QT_HOST=$ROOT/qt-host/6.8.3/gcc_64
QT_ARM=$ROOT/qt-arm/6.8.3
export PATH=$HOME/.local/bin:$QT_HOST/bin:$PATH
mkdir -p "$ROOT/logs"
cmake -S "$ROOT/src/qtbase-6.8.3" -B "$ROOT/build/qtbase-arm" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=$ROOT/sdk/toolchain-armv7.cmake \
  -DQT_HOST_PATH=$QT_HOST \
  -DCMAKE_INSTALL_PREFIX=$QT_ARM \
  -DCMAKE_BUILD_TYPE=Release \
  -DQT_BUILD_EXAMPLES=OFF \
  -DQT_BUILD_TESTS=OFF \
  -DQT_GENERATE_SBOM=OFF \
  -DFEATURE_system_zlib=OFF \
  -DINPUT_opengl=es2 \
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
  -DCMAKE_PREFIX_PATH=$SYSROOT/usr \
  -DCMAKE_FIND_ROOT_PATH="$SYSROOT;$SYSROOT/usr" \
  -DCMAKE_CXX_FLAGS="-I$SYSROOT/usr/include -DEGL_API_FB -DLINUX" \
  -DCMAKE_C_FLAGS="-I$SYSROOT/usr/include -DEGL_API_FB -DLINUX" \
  -DCMAKE_EXE_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib" \
  -DCMAKE_SHARED_LINKER_FLAGS="-L$SYSROOT/usr/lib -L$SYSROOT/lib"
grep CMAKE_CXX_FLAGS:STRING "$ROOT/build/qtbase-arm/CMakeCache.txt"
