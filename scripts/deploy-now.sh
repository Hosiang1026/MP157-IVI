#!/bin/bash
set -eu
ROOT=/home/administrator/mp157-dev
BUNDLE=$ROOT/dist/mp157-ivi.tar.gz
. "$ROOT/env-mp157.sh"
BIND=${IVI_SSH_BIND:-169.254.126.224}
BOARD=${IVI_BOARD_HOST:-169.254.171.210}

echo "probe bind=$BIND board=$BOARD"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  if ping -c1 -W1 -I "$BIND" "$BOARD" >/dev/null 2>&1; then
    echo "ping_ok try=$i"
    break
  fi
  # also try discovering via arp after ping flood
  ping -c1 -W1 -I "$BIND" "$BOARD" >/dev/null 2>&1 || true
  echo "wait $i"
  sleep 2
  if [ "$i" = 12 ]; then
    echo "scanning eth0 for ssh..."
    for tip in 169.254.171.{1..254}; do
      [ "$tip" = "$BIND" ] && continue
      if ping -c1 -W1 -I "$BIND" "$tip" >/dev/null 2>&1; then
        if ssh -o BindAddress="$BIND" -o ConnectTimeout=2 -o StrictHostKeyChecking=no \
            -o UserKnownHostsFile=/dev/null -o BatchMode=yes "root@$tip" 'uname -m' 2>/dev/null | grep -q arm; then
          BOARD=$tip
          echo "found $BOARD"
          break 2
        fi
        echo "ping_only $tip"
      fi
    done
  fi
done

if ! ping -c1 -W2 -I "$BIND" "$BOARD" >/dev/null 2>&1; then
  # try ssh anyway (some boards block icmp)
  if ! ssh -o BindAddress="$BIND" -o ConnectTimeout=5 -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null -o BatchMode=yes "root@$BOARD" 'true' 2>/dev/null; then
    echo "unreachable"
    ip neigh show | grep 169.254 || true
    exit 2
  fi
fi

SSH_OPTS=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15 -o BindAddress="$BIND")
echo "deploying to root@$BOARD ..."
scp "${SSH_OPTS[@]}" "$BUNDLE" "root@$BOARD:/tmp/mp157-ivi.tar.gz"
ssh "${SSH_OPTS[@]}" "root@$BOARD" 'mkdir -p /opt/ivi && rm -rf /opt/ivi/* && cd /opt/ivi && tar xf /tmp/mp157-ivi.tar.gz && chmod +x ivi-shell run-ivi-shell.sh mp157-board-check.sh && ./mp157-board-check.sh || true'
ssh "${SSH_OPTS[@]}" "root@$BOARD" 'pkill -x ivi-shell 2>/dev/null || true; cd /opt/ivi && QT_QPA_PLATFORM=eglfs QT_QPA_EGLFS_INTEGRATION=eglfs_viv nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 & sleep 3; head -n 60 /tmp/ivi-shell.log; pgrep -a ivi-shell || true'
echo deploy_ok
