#!/bin/bash
set -euo pipefail
BOARD=${IVI_BOARD_HOST:-169.254.171.210}
BIND=${IVI_BIND:-169.254.126.224}
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
SSH=(ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
SCP=(scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
if [ -n "$BIND" ]; then
  SSH+=(-o BindAddress="$BIND")
  SCP+=(-o BindAddress="$BIND")
fi

sed -i 's/\r$//' "$ROOT/deploy/ivi-usb-host.sh" "$ROOT/deploy/ivi-usb-host.service" 2>/dev/null || true
"${SCP[@]}" "$ROOT/deploy/ivi-usb-host.sh" "$ROOT/deploy/ivi-usb-host.service" "root@$BOARD:/tmp/"
"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set -e
sed -i 's/\r$//' /tmp/ivi-usb-host.sh /tmp/ivi-usb-host.service
install -m 755 /tmp/ivi-usb-host.sh /opt/ivi/ivi-usb-host.sh
install -m 644 /tmp/ivi-usb-host.service /etc/systemd/system/ivi-usb-host.service
systemctl daemon-reload
systemctl enable ivi-usb-host.service
systemctl restart ivi-usb-host.service
echo "role=$(cat /sys/class/usb_role/49000000.usb-otg-role-switch/role 2>/dev/null)"
echo "vbus=$(cat /sys/class/gpio/gpio92/value 2>/dev/null || echo n/a)"
cat /tmp/ivi-usb-host.log 2>/dev/null || true
REMOTE
