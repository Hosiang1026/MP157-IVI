#!/bin/sh
# WSL2: install host tools + Bootlin ARM toolchain + Qt 6.8.3 (host + cross) + build ivi-shell
set -eu

ROOT=${IVI_WSL_ROOT:-$HOME/mp157-dev}
PROJ=${IVI_PROJ:-/mnt/d/Github/MP157-IVI}
QT_VER=${IVI_QT_VER:-6.8.3}
JOBS=${IVI_JOBS:-$(nproc 2>/dev/null || echo 4)}
BOOTLIN_URL=${BOOTLIN_URL:-https://developer.arm.com/-/media/Files/downloads/gnu-a/9.2-2019.12/binrel/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf.tar.xz}
CMAKE_URL=${CMAKE_URL:-https://github.com/Kitware/CMake/releases/download/v3.30.5/cmake-3.30.5-linux-x86_64.tar.gz}
NINJA_URL=${NINJA_URL:-https://github.com/ninja-build/ninja/releases/download/v1.12.1/ninja-linux.zip}
QT_SRC_URL=${QT_SRC_URL:-https://download.qt.io/official_releases/qt/6.8/${QT_VER}/single/qt-everywhere-src-${QT_VER}.tar.xz}

TOOLS=$ROOT/tools
DL=$ROOT/downloads
SDK=$ROOT/sdk
QT_HOST=$ROOT/qt-host/${QT_VER}/gcc_64
QT_ARM=$ROOT/qt-arm/${QT_VER}
ARM_BUILD=$ROOT/build/qt-arm
TC_DIR=$SDK/gcc92

mkdir -p "$TOOLS" "$DL" "$SDK" "$ROOT/build" "$ROOT/bin"
export PATH="$HOME/.local/bin:$TOOLS/cmake/bin:$TOOLS:$PATH"

log() { printf '[setup] %s\n' "$*"; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

fetch() {
  url=$1
  out=$2
  if [ -f "$out" ] && [ -s "$out" ]; then
    log "exists: $out"
    return 0
  fi
  log "download: $url"
  curl -L --fail --retry 5 --retry-delay 2 -o "$out.partial" "$url"
  mv "$out.partial" "$out"
}

install_host_tools() {
  if ! need_cmd cmake || ! need_cmd ninja || ! need_cmd aqt; then
    log "ensure pip cmake/ninja/aqt"
    python3 -m pip install --user --break-system-packages -q cmake ninja aqtinstall
  fi
  export PATH="$HOME/.local/bin:$PATH"
  log "cmake=$(cmake --version | head -1)"
  log "ninja=$(ninja --version)"
}

install_python_aqt() {
  install_host_tools
}

host_qt_ready() {
  [ -x "$1/libexec/moc" ] || [ -x "$1/bin/moc" ]
}

install_qt_host() {
  if host_qt_ready "$QT_HOST"; then
    log "host Qt already at $QT_HOST"
    return 0
  fi
  install_python_aqt
  log "aqt install host Qt $QT_VER"
  python3 -m aqt install-qt linux desktop "$QT_VER" linux_gcc_64 \
    -O "$ROOT/qt-host" \
    -m qtshadertools
  if ! host_qt_ready "$QT_HOST"; then
    ALT=$(find "$ROOT/qt-host" -type f \( -path '*/libexec/moc' -o -path '*/bin/moc' \) | head -1)
    if [ -n "$ALT" ]; then
      QT_HOST=$(CDPATH= cd -- "$(dirname "$ALT")/.." && pwd)
      log "QT_HOST resolved to $QT_HOST"
    fi
  fi
  host_qt_ready "$QT_HOST" || { log "host Qt install failed"; return 1; }
}

install_bootlin() {
  if [ -d "$TC_DIR" ] && ls "$TC_DIR"/*/bin/*gcc >/dev/null 2>&1; then
    log "GCC 9.2 glibc 2.30 toolchain present"
  else
    fetch "$BOOTLIN_URL" "$DL/gcc-arm-9.2-gnueabihf.tar.xz"
    mkdir -p "$TC_DIR"
    tar -xJf "$DL/gcc-arm-9.2-gnueabihf.tar.xz" -C "$TC_DIR" --strip-components=0
  fi
  TC_GCC=$(ls -1 "$TC_DIR"/*/bin/*-linux-*-gcc 2>/dev/null | head -1)
  [ -n "$TC_GCC" ] || TC_GCC=$(ls -1 "$TC_DIR"/*/bin/*-gcc | head -1)
  TC_PREFIX=${TC_GCC%-gcc}
  CROSS_GCC=${TC_PREFIX}-gcc
  SYSROOT=$("$CROSS_GCC" -print-sysroot)
  [ -n "$SYSROOT" ] && [ -d "$SYSROOT" ] || SYSROOT=$(dirname "$(dirname "$TC_PREFIX")")/armv7-eabihf/sysroot
  if [ ! -d "$SYSROOT" ]; then
    # Bootlin layout: <top>/<tuple>/sysroot
    SYSROOT=$(find "$TC_DIR" -type d -name sysroot | head -1)
  fi
  echo "$TC_PREFIX" >"$SDK/cross-prefix.txt"
  echo "$SYSROOT" >"$SDK/sysroot.txt"
  log "CROSS=$TC_PREFIX"
  log "SYSROOT=$SYSROOT"
  "$CROSS_GCC" --version | head -1
}

install_gl_headers() {
  SYSROOT=$(cat "$SDK/sysroot.txt")
  INC=$SYSROOT/usr/include
  mkdir -p "$INC/EGL" "$INC/GLES2" "$INC/KHR"
  fetch "https://raw.githubusercontent.com/KhronosGroup/EGL-Registry/main/api/KHR/khrplatform.h" "$INC/KHR/khrplatform.h"
  fetch "https://raw.githubusercontent.com/KhronosGroup/EGL-Registry/main/api/EGL/egl.h" "$INC/EGL/egl.h"
  fetch "https://raw.githubusercontent.com/KhronosGroup/EGL-Registry/main/api/EGL/eglext.h" "$INC/EGL/eglext.h"
  fetch "https://raw.githubusercontent.com/KhronosGroup/OpenGL-Registry/main/api/GLES2/gl2.h" "$INC/GLES2/gl2.h"
  fetch "https://raw.githubusercontent.com/KhronosGroup/OpenGL-Registry/main/api/GLES2/gl2ext.h" "$INC/GLES2/gl2ext.h"
  fetch "https://raw.githubusercontent.com/KhronosGroup/OpenGL-Registry/main/api/GLES2/gl2platform.h" "$INC/GLES2/gl2platform.h"
  cp -a "$PROJ/board/mp157/egl/EGL/eglplatform.h" "$INC/EGL/eglplatform.h"
  cp -a "$PROJ/board/mp157/egl/EGL/eglvivante.h" "$INC/EGL/eglvivante.h"
  log "EGL headers in $INC"
}

install_board_libs() {
  SYSROOT=$(cat "$SDK/sysroot.txt")
  SRC=${IVI_BOARD_LIBS:-$ROOT/board-libs}
  if ! ls "$SRC"/libEGL.so* >/dev/null 2>&1; then
    log "missing board libs in $SRC"
    return 1
  fi
  mkdir -p "$SYSROOT/usr/lib" "$SYSROOT/lib"
  cp -a "$SRC"/. "$SYSROOT/usr/lib/"
  for so in "$SYSROOT/usr/lib"/*.so.*; do
    [ -e "$so" ] || continue
    base=$(basename "$so")
    dev=$(printf '%s' "$base" | sed 's/\.so\..*/.so/')
    if [ ! -e "$SYSROOT/usr/lib/$dev" ]; then
      ln -s "$base" "$SYSROOT/usr/lib/$dev"
    fi
  done
  cp -a "$SYSROOT/usr/lib/." "$SYSROOT/lib/"
  # board-lib copy breaks relative soname links and libc/libm ld scripts
  for pair in "libpthread.so.0:libpthread.so" "librt.so.1:librt.so" "libdl.so.2:libdl.so" "libresolv.so.2:libresolv.so" "libutil.so.1:libutil.so"; do
    tgt=${pair%%:*}
    link=${pair##*:}
    if [ -e "$SYSROOT/lib/$tgt" ]; then
      ln -sfn "$tgt" "$SYSROOT/lib/$link"
    fi
  done
  rm -f "$SYSROOT/usr/lib/libc.so" "$SYSROOT/lib/libc.so" "$SYSROOT/usr/lib/libm.so"
  cat >"$SYSROOT/usr/lib/libc.so" <<'EOS'
/* GNU ld script */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/libc.so.6 /usr/lib/libc_nonshared.a  AS_NEEDED ( /lib/ld-linux-armhf.so.3 ) )
EOS
  cat >"$SYSROOT/usr/lib/libm.so" <<'EOS'
/* GNU ld script */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/libm.so.6 )
EOS
  cp -a "$SYSROOT/usr/lib/libc.so" "$SYSROOT/lib/libc.so"
  if [ -e "$SYSROOT/lib/libm-2.30.so" ]; then
    ln -sfn libm-2.30.so "$SYSROOT/lib/libm.so.6"
    ln -sfn libm.so.6 "$SYSROOT/lib/libm.so"
  fi
  log "board libs from $SRC"
}

install_dep_headers() {
  SYSROOT=$(cat "$SDK/sysroot.txt")
  INC=$SYSROOT/usr/include
  fetch "https://www.openssl.org/source/openssl-1.1.1g.tar.gz" "$DL/openssl-1.1.1g.tar.gz"
  fetch "https://github.com/alsa-project/alsa-lib/archive/refs/tags/v1.2.2.tar.gz" "$DL/alsa-lib-1.2.2.tar.gz"
  fetch "https://dbus.freedesktop.org/releases/dbus/dbus-1.12.20.tar.gz" "$DL/dbus-1.12.20.tar.gz"
  mkdir -p "$ROOT/src" "$INC/openssl" "$INC/alsa" "$INC/dbus"
  tar -xzf "$DL/openssl-1.1.1g.tar.gz" -C "$ROOT/src"
  tar -xzf "$DL/alsa-lib-1.2.2.tar.gz" -C "$ROOT/src"
  tar -xzf "$DL/dbus-1.12.20.tar.gz" -C "$ROOT/src"
  cp -a "$ROOT/src/openssl-1.1.1g/include/openssl/." "$INC/openssl/"
  cp -a "$PROJ/board/mp157/deps/openssl/opensslconf.h" "$INC/openssl/opensslconf.h"
  cp -a "$ROOT/src/alsa-lib-1.2.2/include/." "$INC/alsa/"
  find "$ROOT/src/dbus-1.12.20/dbus" -maxdepth 1 -name '*.h' -exec cp -a {} "$INC/dbus/" \;
  cp -a "$PROJ/board/mp157/deps/dbus/dbus-arch-deps.h" "$INC/dbus/dbus-arch-deps.h"
  if [ ! -f "$INC/alsa/asoundlib.h" ]; then
    cat "$ROOT/src/alsa-lib-1.2.2/include/asoundlib-head.h" >"$INC/alsa/asoundlib.h"
    cat >>"$INC/alsa/asoundlib.h" <<'EOF'
#include <endian.h>
#ifndef __GNUC__
#define __inline__ inline
#endif
#include <alsa/asoundef.h>
#include <alsa/version.h>
#include <alsa/global.h>
#include <alsa/input.h>
#include <alsa/output.h>
#include <alsa/error.h>
#include <alsa/conf.h>
#include <alsa/pcm.h>
#include <alsa/timer.h>
#include <alsa/hwdep.h>
#include <alsa/control.h>
#include <alsa/mixer.h>
EOF
    cat "$ROOT/src/alsa-lib-1.2.2/include/asoundlib-tail.h" >>"$INC/alsa/asoundlib.h"
  fi
  cat >"$INC/alsa/version.h" <<'EOF'
#ifndef __ALSA_VERSION_H
#define __ALSA_VERSION_H
#define SND_LIB_MAJOR 1
#define SND_LIB_MINOR 2
#define SND_LIB_SUBMINOR 2
#define SND_LIB_EXTRAVER 1000000
#define SND_LIB_VERSION "1.2.2"
#define SND_LIB_VERSION_MAJOR 1
#define SND_LIB_VERSION_MINOR 2
#define SND_LIB_VERSION_SUBMINOR 2
#endif
EOF
  log "OpenSSL 1.1.1g / ALSA 1.2.2 / DBus headers in $INC"
}

write_toolchain_file() {
  PREFIX=$(cat "$SDK/cross-prefix.txt")
  SYSROOT=$(cat "$SDK/sysroot.txt")
  cat >"$SDK/toolchain-armv7.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR arm)
set(CMAKE_SYSROOT "${SYSROOT}")
set(CMAKE_C_COMPILER "${PREFIX}-gcc")
set(CMAKE_CXX_COMPILER "${PREFIX}-g++")
set(CMAKE_FIND_ROOT_PATH "${SYSROOT};$ROOT/qt-arm/${QT_VER}")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF
  log "wrote $SDK/toolchain-armv7.cmake"
}

fetch_qt_src() {
  SRC_TAR="$DL/qt-everywhere-src-${QT_VER}.tar.xz"
  SRC_DIR="$ROOT/src/qt-everywhere-src-${QT_VER}"
  if [ ! -d "$SRC_DIR" ]; then
    fetch "$QT_SRC_URL" "$SRC_TAR"
    mkdir -p "$ROOT/src"
    log "extract Qt source (slow)"
    tar -xJf "$SRC_TAR" -C "$ROOT/src"
  fi
  echo "$SRC_DIR"
}

build_qt_arm() {
  if [ -f "$QT_ARM/lib/cmake/Qt6/Qt6Config.cmake" ]; then
    log "ARM Qt already at $QT_ARM"
    return 0
  fi
  install_host_tools
  install_bootlin
  write_toolchain_file
  install_gl_headers
  install_dep_headers
  install_board_libs
  SRC=$(fetch_qt_src)
  mkdir -p "$ARM_BUILD"
  cd "$ARM_BUILD"
  if [ ! -f CMakeCache.txt ]; then
    log "configure ARM Qt (eglfs_viv)"
    "$SRC/configure" \
      -prefix "$QT_ARM" \
      -release \
      -nomake examples \
      -nomake tests \
      -qt-host-path "$QT_HOST" \
      -opengl es2 \
      -skip qtwebengine -skip qtwebview -skip qt3d -skip qtquick3d \
      -skip qtmultimedia -skip qtlocation -skip qtpositioning \
      -skip qtsensors -skip qtconnectivity -skip qtserialbus \
      -skip qtserialport -skip qtcharts -skip qtdatavis3d \
      -skip qtscxml -skip qtremoteobjects -skip qthttpserver \
      -skip qtgrpc -skip qtprotobuf -skip qtopcua \
      -skip qtvirtualkeyboard -skip qtwebsockets -skip qtwebchannel \
      -skip qtspeech -skip qtnetworkauth -skip qt5compat \
      -- \
      -DCMAKE_TOOLCHAIN_FILE="$SDK/toolchain-armv7.cmake" \
      -DQT_FEATURE_opengles2=ON \
      -DQT_FEATURE_egl=ON \
      -DQT_FEATURE_eglfs=ON \
      -DQT_FEATURE_eglfs_viv=ON \
      -DQT_FEATURE_kms=OFF \
      -DQT_FEATURE_gbm=OFF \
      -DQT_FEATURE_eglfs_gbm=OFF \
      -DQT_FEATURE_linuxfb=OFF \
      -DQT_FEATURE_xcb=OFF \
      -DQT_FEATURE_wayland=OFF
  fi
  log "build ARM Qt -j$JOBS (may take 1-3h)"
  cmake --build . -j"$JOBS"
  cmake --install .
  log "ARM Qt installed: $QT_ARM"
}

write_env() {
  PREFIX=$(cat "$SDK/cross-prefix.txt")
  cat >"$ROOT/env-mp157.sh" <<EOF
# source $ROOT/env-mp157.sh
export PATH="$TOOLS/cmake/bin:$TOOLS:\$PATH"
export IVI_SDK_ENV="$ROOT/env-mp157.sh"
export CC=${PREFIX}-gcc
export CXX=${PREFIX}-g++
export AR=${PREFIX}-ar
export STRIP=${PREFIX}-strip
export OECORE_TARGET_SYSROOT="$(cat "$SDK/sysroot.txt")"
export IVI_QT6_DIR="$QT_ARM"
export CMAKE_TOOLCHAIN_FILE="$SDK/toolchain-armv7.cmake"
export PATH="$(dirname "$PREFIX"):\$PATH"
EOF
  log "env file: $ROOT/env-mp157.sh"
}

build_ivi() {
  [ -d "$PROJ" ] || { log "project missing: $PROJ"; return 1; }
  # shellcheck disable=SC1090
  . "$ROOT/env-mp157.sh"
  export IVI_BUILD_DIR="$ROOT/build/ivi"
  export IVI_STAGE_DIR="$ROOT/dist/mp157-ivi"
  export IVI_BUNDLE="$ROOT/dist/mp157-ivi.tar.gz"
  sh "$PROJ/scripts/build-mp157.sh"
  sh "$PROJ/scripts/pack-mp157.sh"
  log "bundle: $IVI_BUNDLE"
}

install_st_sdk_if_present() {
  # If user dropped official ST SDK tarball/script, prefer it
  CAND=$(ls "$DL"/SDK-x86_64-stm32mp1*.tar.gz "$DL"/en.SDK-x86_64-stm32mp1*.tar.gz 2>/dev/null | head -1 || true)
  if [ -z "${CAND:-}" ]; then
    log "no ST SDK in $DL (optional). Put SDK-x86_64-stm32mp1-*.tar.gz there for official toolchain."
    return 0
  fi
  log "found ST SDK: $CAND"
  mkdir -p "$SDK/st-extract"
  tar -xzf "$CAND" -C "$SDK/st-extract"
  SH=$(find "$SDK/st-extract" -name 'st-image-*-toolchain-*.sh' | head -1)
  [ -n "$SH" ] || { log "toolchain .sh not found in ST package"; return 1; }
  chmod +x "$SH"
  "$SH" -d "$SDK/st" -y
  ENVF=$(find "$SDK/st" -name 'environment-setup-cortexa7*' | head -1)
  log "ST env: $ENVF"
  ln -sfn "$ENVF" "$ROOT/env-st.sh"
}

case "${1:-all}" in
  tools) install_host_tools ;;
  host-qt) install_host_tools; install_qt_host ;;
  bootlin) install_host_tools; install_bootlin; write_toolchain_file; install_gl_headers; install_dep_headers; install_board_libs; write_env ;;
  qt-arm) install_qt_host; build_qt_arm; write_env ;;
  ivi) write_env; build_ivi ;;
  st) install_st_sdk_if_present ;;
  all)
    install_host_tools
    install_qt_host
    install_st_sdk_if_present
    install_bootlin
    write_toolchain_file
    build_qt_arm
    write_env
    build_ivi
    ;;
  *)
    echo "usage: $0 {all|tools|host-qt|bootlin|qt-arm|ivi|st}"
    exit 1
    ;;
esac
