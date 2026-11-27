#!/bin/sh
set -eu

ROOT=${IVI_WSL_ROOT:-$HOME/mp157-dev}
PROJ=${IVI_PROJ:-/mnt/d/Github/MP157-IVI}
BOARD=${IVI_BOARD_HOST:-169.254.171.210}
BIND=${IVI_SSH_BIND:-169.254.126.224}
BUNDLE=${IVI_BUNDLE:-$ROOT/dist/mp157-ivi.tar.gz}

. "$ROOT/env-mp157.sh"
export IVI_BUILD_DIR=${IVI_BUILD_DIR:-$ROOT/build/ivi}
export IVI_STAGE_DIR=${IVI_STAGE_DIR:-$ROOT/dist/mp157-ivi}
export IVI_BUNDLE="$BUNDLE"
export IVI_QT6_DIR=${IVI_QT6_DIR:-$ROOT/qt-arm/${IVI_QT_VER:-6.8.3}}

sh "$PROJ/scripts/build-mp157.sh"
sh "$PROJ/scripts/pack-mp157.sh"

SSH="ssh -o BindAddress=$BIND -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
SCP="scp -o BindAddress=$BIND -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"

$SCP "$BUNDLE" "root@$BOARD:/tmp/mp157-ivi.tar.gz"
$SSH "root@$BOARD" 'mkdir -p /opt/ivi && rm -rf /opt/ivi/* && tar xf /tmp/mp157-ivi.tar.gz -C /opt/ivi && chmod +x /opt/ivi/ivi-shell /opt/ivi/run-ivi-shell.sh /opt/ivi/mp157-board-check.sh && /opt/ivi/mp157-board-check.sh || true'
$SSH "root@$BOARD" 'cp /opt/ivi/ivi-shell.service /etc/systemd/system/ 2>/dev/null || true; systemctl daemon-reload 2>/dev/null || true; systemctl disable --now ivi-shell 2>/dev/null || true; cd /opt/ivi && QT_QPA_PLATFORM=eglfs ./run-ivi-shell.sh' &
echo "deployed $BUNDLE -> root@$BOARD:/opt/ivi"
