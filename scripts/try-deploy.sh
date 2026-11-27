#!/bin/bash
set -eux
ROOT=/home/administrator/mp157-dev
PROJ=/mnt/d/Github/MP157-IVI
. "$ROOT/env-mp157.sh"
BOARD=${IVI_BOARD_HOST:-169.254.171.210}
BIND=${IVI_SSH_BIND:-}
BUNDLE=$ROOT/dist/mp157-ivi.tar.gz
ls -lh "$BUNDLE"
# detect bind address if not set
if [ -z "$BIND" ]; then
  BIND=$(ip -4 addr show | awk '/169\.254\./ {print $2}' | cut -d/ -f1 | head -1 || true)
fi
echo "BOARD=$BOARD BIND=${BIND:-none}"
SSH_OPTS=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)
if [ -n "$BIND" ]; then
  SSH_OPTS+=(-o BindAddress="$BIND")
fi
if ! ping -c1 -W2 "$BOARD" >/dev/null 2>&1; then
  echo "board_unreachable"
  exit 2
fi
scp "${SSH_OPTS[@]}" "$BUNDLE" "root@$BOARD:/tmp/mp157-ivi.tar.gz"
ssh "${SSH_OPTS[@]}" "root@$BOARD" 'mkdir -p /opt/ivi && rm -rf /opt/ivi/* && cd /opt/ivi && tar xf /tmp/mp157-ivi.tar.gz && chmod +x /opt/ivi/ivi-shell /opt/ivi/run-ivi-shell.sh /opt/ivi/mp157-board-check.sh && /opt/ivi/mp157-board-check.sh || true'
# start UI (background on board)
ssh "${SSH_OPTS[@]}" "root@$BOARD" 'pkill -x ivi-shell 2>/dev/null || true; cd /opt/ivi && QT_QPA_PLATFORM=eglfs QT_QPA_EGLFS_INTEGRATION=eglfs_viv nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 & sleep 2; head -n 40 /tmp/ivi-shell.log; pgrep -a ivi-shell || true'
echo deploy_ok
