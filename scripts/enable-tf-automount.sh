#!/bin/bash
set -euo pipefail
BOARD=${IVI_BOARD_HOST:-192.168.2.100}
BIND=${IVI_BIND:-}
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
SSH=(ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
SCP=(scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=12)
if [ -n "$BIND" ]; then
  SSH+=(-o BindAddress="$BIND")
  SCP+=(-o BindAddress="$BIND")
  ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
fi

ok=0
for i in $(seq 1 12); do
  if "${SSH[@]}" "root@$BOARD" "echo up"; then ok=1; break; fi
  sleep 3
done
[ "$ok" = 1 ]

sed -i 's/\r$//' \
  "$ROOT/deploy/ivi-tf-mount.sh" \
  "$ROOT/deploy/99-ivi-tf-automount.rules" \
  "$ROOT/deploy/ivi-tf-automount.service" 2>/dev/null || true

FILES=(
  "$ROOT/deploy/ivi-tf-mount.sh"
  "$ROOT/deploy/99-ivi-tf-automount.rules"
  "$ROOT/deploy/ivi-tf-automount.service"
)
[ -f "$ROOT/deploy/tf-exfat/mount.exfat-fuse" ] && FILES+=("$ROOT/deploy/tf-exfat/mount.exfat-fuse")
[ -f "$ROOT/deploy/tf-exfat/libfuse.so.2.9.9" ] && FILES+=("$ROOT/deploy/tf-exfat/libfuse.so.2.9.9")

"${SCP[@]}" "${FILES[@]}" "root@$BOARD:/tmp/"

"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set -e
mkdir -p /opt/ivi /etc/udev/rules.d
sed -i 's/\r$//' /tmp/ivi-tf-mount.sh /tmp/99-ivi-tf-automount.rules /tmp/ivi-tf-automount.service 2>/dev/null || true
install -m 755 /tmp/ivi-tf-mount.sh /opt/ivi/ivi-tf-mount.sh
install -m 644 /tmp/99-ivi-tf-automount.rules /etc/udev/rules.d/99-ivi-tf-automount.rules
install -m 644 /tmp/ivi-tf-automount.service /etc/systemd/system/ivi-tf-automount.service

if [ -f /tmp/libfuse.so.2.9.9 ]; then
  install -m 644 /tmp/libfuse.so.2.9.9 /lib/libfuse.so.2.9.9
  install -m 644 /tmp/libfuse.so.2.9.9 /usr/lib/libfuse.so.2.9.9
  ln -sfn libfuse.so.2.9.9 /lib/libfuse.so.2
  ln -sfn libfuse.so.2.9.9 /lib/libfuse.so
  ln -sfn libfuse.so.2.9.9 /usr/lib/libfuse.so.2
  ln -sfn libfuse.so.2.9.9 /usr/lib/libfuse.so
  cp /lib/libfuse.so.2.9.9 /opt/ivi/libfuse.so.2.9.9
fi
if [ -f /tmp/mount.exfat-fuse ]; then
  /bin/rm -f /sbin/mount.exfat-fuse /sbin/mount.exfat /usr/sbin/mount.exfat-fuse /usr/sbin/mount.exfat
  /bin/cp -f /tmp/mount.exfat-fuse /sbin/mount.exfat-fuse
  chmod 755 /sbin/mount.exfat-fuse
  ln -sfn mount.exfat-fuse /sbin/mount.exfat
  /bin/cp -f /sbin/mount.exfat-fuse /opt/ivi/mount.exfat-fuse
fi

udevadm control --reload-rules 2>/dev/null || true
udevadm trigger --subsystem-match=block 2>/dev/null || true
systemctl daemon-reload
systemctl enable ivi-tf-automount.service
systemctl start ivi-tf-automount.service
/opt/ivi/ivi-tf-mount.sh scan
echo '--- lsblk ---'
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINT
echo '--- findmnt ---'
findmnt /mnt/tf 2>/dev/null || echo not_mounted
echo '--- log ---'
tail -20 /tmp/ivi-tf-mount.log 2>/dev/null || true
REMOTE
