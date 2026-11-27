$BIND = "169.254.126.224"
$BOARD = "169.254.171.210"
$ssh = @(
  "-o", "BindAddress=$BIND",
  "-o", "StrictHostKeyChecking=no",
  "-o", "UserKnownHostsFile=/dev/null",
  "-o", "ConnectTimeout=15"
)
Start-Sleep -Seconds 2
& ssh @ssh "root@$BOARD" @'
echo ===statusDump===
grep statusDump /root/.config/MP157/ivi-shell.conf || echo NONE
echo ===keys===
grep -E '^(wifi|bluetooth|volume)=' /root/.config/MP157/ivi-shell.conf || true
echo ===log===
grep STATUS_DUMP /tmp/ivi-shell.log | tail -3 || true
echo ===os===
date
iwconfig wlan0 2>/dev/null | head -4
bluetoothctl show 2>/dev/null | grep Powered
'@
