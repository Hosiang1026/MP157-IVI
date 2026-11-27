#!/bin/sh
killall -9 ivi-shell mxapp2 mxapp 2>/dev/null
pkill -9 -f board-cap 2>/dev/null
pkill -9 -f board-find 2>/dev/null
pkill -9 -f run-ivi-shell 2>/dev/null
sleep 2
echo 0 >/sys/class/graphics/fb0/blank
cd /opt/ivi
nohup ./run-ivi-shell.sh >/tmp/ivi-shell.log 2>&1 &
exec python3 /tmp/cap-boot-splash-remote.py
