$ErrorActionPreference = "Stop"
$BIND = "169.254.126.224"
$BOARD = "169.254.171.210"
$ROOT = "d:\Github\MP157-IVI"
$BIN = Join-Path $ROOT "build-mp157\src\shell\ivi-shell"
$ssh = @(
  "-o", "BindAddress=$BIND",
  "-o", "StrictHostKeyChecking=no",
  "-o", "UserKnownHostsFile=/dev/null",
  "-o", "ConnectTimeout=15"
)

$epoch = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
& ssh @ssh "root@$BOARD" "killall -9 ivi-shell mxapp2 mxapp 2>/dev/null; sleep 1; date -u -s @$epoch; ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime; echo Asia/Shanghai >/etc/timezone; true"
& scp @ssh $BIN "root@${BOARD}:/opt/ivi/ivi-shell"
& scp @ssh (Join-Path $ROOT "scripts\run-ivi-shell.sh") "root@${BOARD}:/opt/ivi/run-ivi-shell.sh"
& scp @ssh (Join-Path $ROOT "board\mp157\board.env.example") "root@${BOARD}:/opt/ivi/board.env"
& scp @ssh (Join-Path $ROOT "apps\map\Main.qml") "root@${BOARD}:/opt/ivi/apps/map/Main.qml"
& scp @ssh (Join-Path $ROOT "apps\carplay\Main.qml") "root@${BOARD}:/opt/ivi/apps/carplay/Main.qml"
& scp @ssh (Join-Path $ROOT "apps\radio\Main.qml") "root@${BOARD}:/opt/ivi/apps/radio/Main.qml"
& scp @ssh (Join-Path $ROOT "apps\settings\Main.qml") "root@${BOARD}:/opt/ivi/apps/settings/Main.qml"
& scp @ssh (Join-Path $ROOT "apps\weather\Main.qml") "root@${BOARD}:/opt/ivi/apps/weather/Main.qml"
& ssh @ssh "root@$BOARD" "mkdir -p /opt/ivi/maps"
& scp -r @ssh (Join-Path $ROOT "assets\maps\*") "root@${BOARD}:/opt/ivi/maps/"

$remote = @"
set +e
chmod 755 /opt/ivi/ivi-shell /opt/ivi/run-ivi-shell.sh
killall -9 mxapp2 mxapp ivi-shell 2>/dev/null
sleep 1
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null
export IVI_TIME_EPOCH=$epoch
export TZ=Asia/Shanghai
date -u -s @$epoch >/dev/null 2>&1 || true
ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime 2>/dev/null || true
echo Asia/Shanghai >/etc/timezone 2>/dev/null || true
grep -q '^TZ=' /opt/ivi/board.env 2>/dev/null || echo TZ=Asia/Shanghai >>/opt/ivi/board.env
cd /opt/ivi
nohup env IVI_TIME_EPOCH=$epoch TZ=Asia/Shanghai ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
sleep 5
date
ps | grep ivi-shell | grep -v grep
pid=`$(ps | awk '/\.\/ivi-shell/ && !/awk/ {print `$1; exit}')
echo pid=`$pid
if [ -n "`$pid" ]; then
  cat /proc/`$pid/status | grep -E 'State|VmRSS'
fi
ls /opt/ivi/maps/tiles 2>/dev/null | head
grep -vE 'TouchPoint|reporting Touch' /tmp/ivi-shell.log | head -n 30
"@
& ssh @ssh "root@$BOARD" $remote
Write-Host "DONE"
