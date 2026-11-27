#!/bin/sh
IF=wlan0
CONF=/etc/wpa_supplicant.conf

killall -q wpa_supplicant udhcpc 2>/dev/null
dhcpcd -k "$IF" 2>/dev/null || true
sleep 1
ip link set "$IF" up
iw "$IF" set power_save off 2>/dev/null || true

# disable bgscan thrashing
if ! grep -q 'bgscan=' "$CONF" 2>/dev/null; then
  sed -i '/^network={/i bgscan=""' "$CONF"
fi
# prefer staying on this BSS
if ! grep -q 'disable_ht=' "$CONF" 2>/dev/null; then
  :
fi

rm -f /var/run/wpa_supplicant/"$IF"
mkdir -p /var/run/wpa_supplicant
wpa_supplicant -B -i "$IF" -c "$CONF" -D nl80211,wext

i=0
while [ "$i" -lt 25 ]; do
  iw "$IF" set power_save off 2>/dev/null || true
  if iw "$IF" link 2>/dev/null | grep -q 'SSID:'; then
    echo LINK_OK
    break
  fi
  i=$((i + 1))
  sleep 1
done
iw "$IF" link

# must stay up a few seconds or CPE will keep kicking
sleep 4
if ! iw "$IF" link 2>/dev/null | grep -q 'SSID:'; then
  echo DROPPED_AGAIN
  dmesg | grep -iE 'DEAUTH|Link UP|Link down' | tail -12
  exit 2
fi

echo STILL_UP
ip -4 addr flush dev "$IF" 2>/dev/null || true
# dhcpcd owns leases on many boards; use it after release
dhcpcd -n "$IF" 2>&1 | tail -15 || udhcpc -i "$IF" -n -q -t 10 -A 1

# keepalive against aggressive CPE idle kick
( while true; do
    gw=$(ip -4 route show default dev "$IF" 2>/dev/null | awk '{print $3; exit}')
    [ -n "$gw" ] && ping -c 1 -W 1 "$gw" >/dev/null 2>&1
    iw "$IF" set power_save off 2>/dev/null || true
    sleep 10
  done ) >/dev/null 2>&1 &

echo ====
iw "$IF" link
ip -4 addr show "$IF"
dmesg | grep -iE 'DEAUTH|Link UP|Link down' | tail -10
