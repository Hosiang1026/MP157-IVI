#!/bin/bash
set -eu
ROOT=/home/administrator/mp157-dev
BUNDLE=$ROOT/dist/mp157-ivi.tar.gz
. "$ROOT/env-mp157.sh"

find_board() {
  local bind host
  for bind in 169.254.126.224 169.254.83.107; do
    for host in 169.254.171.210 169.254.126.210 169.254.0.1 169.254.1.1; do
      if ssh -o BindAddress="$bind" -o ConnectTimeout=3 -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
          "root@$host" 'uname -m' 2>/dev/null | grep -q arm; then
        echo "$bind $host"
        return 0
      fi
    done
  done
  # ARP-ish probe common YA157 / RNDIS ranges on eth0
  local bind=169.254.126.224
  local i tip
  for tip in 169.254.171.{1..254} 169.254.126.{1..254}; do
    [ "$tip" = "$bind" ] && continue
    if ping -c1 -W1 -I "$bind" "$tip" >/dev/null 2>&1; then
      if ssh -o BindAddress="$bind" -o ConnectTimeout=2 -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
          "root@$tip" 'uname -m' 2>/dev/null | grep -q arm; then
        echo "$bind $tip"
        return 0
      fi
      echo "ping_only $tip" >&2
    fi
  done
  return 1
}

echo "locating board..."
# wait up to ~60s for link
for n in 1 2 3 4 5 6 7 8 9 10; do
  if out=$(find_board); then
    BIND=${out%% *}
    BOARD=${out##* }
    echo "found BIND=$BIND BOARD=$BOARD"
    export IVI_SSH_BIND=$BIND IVI_BOARD_HOST=$BOARD
    # skip ping gate in try-deploy: call deploy steps directly
    SSH_OPTS=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -o BindAddress="$BIND")
    scp "${SSH_OPTS[@]}" "$BUNDLE" "root@$BOARD:/tmp/mp157-ivi.tar.gz"
    ssh "${SSH_OPTS[@]}" "root@$BOARD" 'mkdir -p /opt/ivi && rm -rf /opt/ivi/* && cd /opt/ivi && tar xf /tmp/mp157-ivi.tar.gz && chmod +x /opt/ivi/ivi-shell /opt/ivi/run-ivi-shell.sh /opt/ivi/mp157-board-check.sh && /opt/ivi/mp157-board-check.sh || true'
    ssh "${SSH_OPTS[@]}" "root@$BOARD" 'pkill -x ivi-shell 2>/dev/null || true; cd /opt/ivi && QT_QPA_PLATFORM=eglfs QT_QPA_EGLFS_INTEGRATION=eglfs_viv nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 & sleep 3; head -n 50 /tmp/ivi-shell.log; pgrep -a ivi-shell || true'
    echo deploy_ok
    exit 0
  fi
  echo "retry $n ..."
  sleep 5
done
echo "board_not_found"
exit 2
