#!/bin/sh
set -eu

ROLE=/sys/class/usb_role/49000000.usb-otg-role-switch/role
VBUS=92
LOG=/tmp/ivi-usb-host.log

log() { echo "$(date '+%H:%M:%S') $*" >>"$LOG" 2>/dev/null || true; }

# TCPM/typec 未创建端口时，fusb302 占着 vbus-5v 且保持低电平；解绑后由本脚本拉高做 Host
if [ -e /sys/bus/i2c/drivers/fusb302/0-0022 ]; then
  echo 0-0022 >/sys/bus/i2c/drivers/fusb302/unbind 2>/dev/null || true
  log "fusb302 unbound"
fi

if [ -e "$ROLE" ]; then
  echo host >"$ROLE" || true
  log "role=$(cat "$ROLE" 2>/dev/null || echo ?)"
fi

if [ ! -d /sys/class/gpio/gpio${VBUS} ]; then
  echo "$VBUS" >/sys/class/gpio/export 2>/dev/null || true
fi
if [ -d /sys/class/gpio/gpio${VBUS} ]; then
  echo out >/sys/class/gpio/gpio${VBUS}/direction 2>/dev/null || true
  echo 1 >/sys/class/gpio/gpio${VBUS}/value 2>/dev/null || true
  log "vbus=${VBUS}=$(cat /sys/class/gpio/gpio${VBUS}/value 2>/dev/null || echo ?)"
else
  log "vbus gpio${VBUS} unavailable"
fi
