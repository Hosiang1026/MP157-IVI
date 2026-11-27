#!/bin/bash
set -u
BIND=169.254.126.224
BOARD=169.254.171.210
ip route replace 169.254.0.0/16 dev eth0 metric 50 2>/dev/null || true
SSH=(ssh -o BindAddress="$BIND" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10)

ok=0
for i in 1 2 3 4 5 6 7 8 9 10; do
  echo "try $i"
  if "${SSH[@]}" "root@$BOARD" "echo ssh-ok"; then
    ok=1
    break
  fi
  sleep 5
done
[ "$ok" = 1 ] || { echo "ssh dead"; exit 1; }

cd /tmp
rm -rf ivi-fonts && mkdir ivi-fonts
cp /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf \
   /usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf \
   /mnt/c/Windows/Fonts/simhei.ttf ivi-fonts/
tar czf ivi-fonts.tar.gz -C ivi-fonts .
ls -lh ivi-fonts.tar.gz

"${SSH[@]}" "root@$BOARD" 'cat >/tmp/ivi-fonts.tar.gz' < /tmp/ivi-fonts.tar.gz
sed -i 's/\r$//' /mnt/d/Github/MP157-IVI/scripts/run-ivi-shell.sh
"${SSH[@]}" "root@$BOARD" 'cat >/opt/ivi/run-ivi-shell.sh' < /mnt/d/Github/MP157-IVI/scripts/run-ivi-shell.sh

"${SSH[@]}" "root@$BOARD" bash -s <<'REMOTE'
set +e
chmod 755 /opt/ivi/run-ivi-shell.sh
mkdir -p /opt/ivi/qt/lib/fonts
cd /opt/ivi/qt/lib/fonts
gunzip -c /tmp/ivi-fonts.tar.gz | tar xf -
ls -la
if [ -x /usr/bin/mxapp2 ]; then mv /usr/bin/mxapp2 /usr/bin/mxapp2.disabled; fi
if [ -x /bin/mxapp2 ] && [ ! -L /bin/mxapp2 ]; then mv /bin/mxapp2 /bin/mxapp2.disabled; fi
killall -9 mxapp2 mxapp ivi-shell 2>/dev/null
sleep 1
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null
cd /opt/ivi
nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 6
ps | grep ivi-shell | grep -v grep
grep -E 'font|Font|Cannot|error|Error' /tmp/ivi-shell.log | head -30
REMOTE
