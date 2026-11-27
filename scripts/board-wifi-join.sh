#!/bin/sh
set +e
SSID=${1:-GEV65G2}
PSK=${2:-tamagawa}
IFACE=${IVI_WIFI_IFACE:-wlan0}
killall -q wpa_supplicant udhcpc 2>/dev/null
ip link set "$IFACE" up
mkdir -p /var/run/wpa_supplicant
{
  printf '%s\n' 'ctrl_interface=/var/run/wpa_supplicant' 'ap_scan=1' 'update_config=1' ''
  wpa_passphrase "$SSID" "$PSK"
} >/etc/wpa_supplicant.conf
wpa_supplicant -B -i "$IFACE" -c /etc/wpa_supplicant.conf -D nl80211,wext
i=0
while [ $i -lt 20 ]; do
  st=$(wpa_cli -i "$IFACE" status 2>/dev/null | grep wpa_state= | cut -d= -f2)
  echo "state=$st"
  [ "$st" = "COMPLETED" ] && break
  i=$((i+1))
  sleep 1
done
udhcpc -i "$IFACE" -n -q -t 8
echo SSID=$(iwgetid "$IFACE" -r)
ip -4 addr show "$IFACE" | sed -n 's/.*inet /inet /p'
ping -c 2 -W 3 1.1.1.1
