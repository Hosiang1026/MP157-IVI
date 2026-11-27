#!/bin/bash
set -eux
BIND=169.254.126.224
BOARD=169.254.171.210
TCLIB=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/lib
SSH_OPTS=(-o BindAddress=${BIND} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20)
ip route replace ${BOARD}/32 dev eth0 src ${BIND} 2>/dev/null || true

scp "${SSH_OPTS[@]}" \
  "${TCLIB}/libstdc++.so.6.0.28" \
  "${TCLIB}/libgcc_s.so.1" \
  "root@${BOARD}:/opt/ivi/qt/lib/"

ssh "${SSH_OPTS[@]}" "root@${BOARD}" 'cd /opt/ivi/qt/lib && ln -sfn libstdc++.so.6.0.28 libstdc++.so.6 && ln -sfn libstdc++.so.6.0.28 libstdc++.so && ls -l libstdc++* libgcc_s*'
ssh "${SSH_OPTS[@]}" "root@${BOARD}" 'killall ivi-shell 2>/dev/null || true; cd /opt/ivi && QT_QPA_PLATFORM=eglfs QT_QPA_EGLFS_INTEGRATION=eglfs_viv nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 & sleep 6; head -n 100 /tmp/ivi-shell.log; ps | grep ivi-shell | grep -v grep || true'
