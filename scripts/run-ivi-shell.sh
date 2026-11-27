#!/bin/sh
set -eu

DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
cd "$DIR"

killall -q mxapp2 mxapp 2>/dev/null || true
psplash-write QUIT 2>/dev/null || true
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null || true

if [ -f "$DIR/board.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$DIR/board.env"
  set +a
elif [ -f /opt/ivi/board.env ]; then
  set -a
  # shellcheck disable=SC1091
  . /opt/ivi/board.env
  set +a
fi

mkdir -p "${IVI_LOG_DIR:-$DIR/logs}" || true
: "${IVI_LOG_DIR:=$DIR/logs}"
export IVI_LOG_DIR

: "${TZ:=Asia/Shanghai}"
export TZ
# board tools (iw/ip/wpa_cli) live in /sbin; QProcess inherits this PATH
case ":${PATH:-}:" in
  *:/sbin:*) ;;
  *) PATH="${PATH:-/usr/bin}:/sbin:/bin"; export PATH ;;
esac
if [ -n "${IVI_TIME_EPOCH:-}" ]; then
  date -u -s "@${IVI_TIME_EPOCH}" >/dev/null 2>&1 || true
fi
if [ -f /usr/share/zoneinfo/Asia/Shanghai ]; then
  ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime 2>/dev/null || true
  echo Asia/Shanghai >/etc/timezone 2>/dev/null || true
fi

if [ -d "$DIR/qt/lib" ]; then
  export LD_LIBRARY_PATH="$DIR/qt/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
if [ -d "$DIR/qt/plugins" ]; then
  export QT_PLUGIN_PATH="$DIR/qt/plugins${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
fi
if [ -d "$DIR/qt/qml" ]; then
  export QML2_IMPORT_PATH="$DIR/qt/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
fi
if [ -d "$DIR/qt/lib/fonts" ]; then
  export QT_QPA_FONTDIR="$DIR/qt/lib/fonts"
fi

: "${QT_QPA_EGLFS_PHYSICAL_WIDTH:=154}"
: "${QT_QPA_EGLFS_PHYSICAL_HEIGHT:=87}"
: "${QT_QPA_FB_FORCE_FULLSCREEN:=1}"
: "${QSG_RENDER_LOOP:=basic}"
: "${QT_ENABLE_HIGHDPI_SCALING:=0}"
: "${QT_LOGGING_RULES:=*.debug=false}"
: "${QT_QPA_EGLFS_FORCE888:=1}"
: "${QML_DISK_CACHE_PATH:=$DIR/qmlcache}"
mkdir -p "$QML_DISK_CACHE_PATH" 2>/dev/null || true
export QT_QPA_EGLFS_PHYSICAL_WIDTH QT_QPA_EGLFS_PHYSICAL_HEIGHT QT_QPA_FB_FORCE_FULLSCREEN
export QSG_RENDER_LOOP QT_ENABLE_HIGHDPI_SCALING QT_LOGGING_RULES QT_QPA_EGLFS_FORCE888
export QML_DISK_CACHE_PATH
# 限制 Qt scenegraph 纹理预算，避免半 G 板被纹理顶满
: "${QSG_RENDER_TIMING:=0}"
export QSG_RENDER_TIMING

if [ -z "${QT_QPA_PLATFORM:-}" ]; then
  export QT_QPA_PLATFORM=eglfs
fi

if [ "$QT_QPA_PLATFORM" = eglfs ]; then
  : "${QT_QPA_EGLFS_INTEGRATION:=eglfs_viv}"
  : "${QT_QPA_EGLFS_FB:=/dev/fb0}"
  : "${QT_EGLFS_IMX6_NO_FB_MULTI_BUFFER:=1}"
  export QT_QPA_EGLFS_INTEGRATION QT_QPA_EGLFS_FB QT_EGLFS_IMX6_NO_FB_MULTI_BUFFER
fi
# 只用显式触摸设备，避免再挂 generic evdevtouch 造成双触点
if [ -z "${QT_QPA_EVDEV_TOUCHSCREEN_PARAMETERS:-}" ] && [ -e /dev/input/event0 ]; then
  export QT_QPA_EVDEV_TOUCHSCREEN_PARAMETERS=/dev/input/event0
fi
unset QT_QPA_GENERIC_PLUGINS 2>/dev/null || true

exec ./ivi-shell "$@"
