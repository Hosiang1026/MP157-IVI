#!/bin/bash
set -eux
BIND=169.254.126.224
BOARD=169.254.171.210
BUNDLE=/home/administrator/mp157-dev/dist/mp157-ivi.tar.gz

# prefer ASIX eth0 over Tailscale eth8 for this host
ip route del 169.254.0.0/16 dev eth8 2>/dev/null || true
ip route replace 169.254.0.0/16 dev eth0 metric 50
ip route replace ${BOARD}/32 dev eth0 src ${BIND}

SSH_OPTS=(-o BindAddress=${BIND} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=30)

ssh "${SSH_OPTS[@]}" root@${BOARD} 'uname -a'
scp "${SSH_OPTS[@]}" "${BUNDLE}" "root@${BOARD}:/tmp/mp157-ivi.tar.gz"
ssh "${SSH_OPTS[@]}" root@${BOARD} 'mkdir -p /opt/ivi && rm -rf /opt/ivi/* && cd /opt/ivi && gunzip -c /tmp/mp157-ivi.tar.gz | tar xf - && chmod +x ivi-shell run-ivi-shell.sh mp157-board-check.sh && ./mp157-board-check.sh || true'
ssh "${SSH_OPTS[@]}" root@${BOARD} 'killall -9 mxapp2 mxapp ivi-shell 2>/dev/null || true; [ -x /usr/bin/mxapp2 ] && mv /usr/bin/mxapp2 /usr/bin/mxapp2.disabled; cd /opt/ivi && nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 & sleep 5; head -n 100 /tmp/ivi-shell.log; echo ---; ps | grep ivi-shell | grep -v grep || true'
echo DEPLOY_DONE
