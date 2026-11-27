#!/bin/sh
IF=wlan0
SSID=FPV6_5G
PSK=tamagawa
CONF=/etc/wpa_supplicant.conf

killall -q wpa_supplicant udhcpc 2>/dev/null
dhcpcd -k "$IF" 2>/dev/null || true
sleep 1
ip link set "$IF" up
iw "$IF" set power_save off 2>/dev/null || true

BODY=$(wpa_passphrase "$SSID" "$PSK")
{
  echo "ctrl_interface=/var/run/wpa_supplicant"
  echo "ap_scan=1"
  echo "update_config=1"
  echo "bgscan=\"\""
  echo
  echo "$BODY"
} > "$CONF"

rm -f /var/run/wpa_supplicant/"$IF"
mkdir -p /var/run/wpa_supplicant
wpa_supplicant -B -i "$IF" -c "$CONF" -D nl80211,wext

i=1
while [ "$i" -le 25 ]; do
  iw "$IF" set power_save off 2>/dev/null || true
  ST=$(wpa_cli -i "$IF" status 2>/dev/null || true)
  echo "t=$i $(echo "$ST" | grep -E 'wpa_state=|ssid=' | tr '\n' ' ')"
  echo "$ST" | grep -q 'wpa_state=COMPLETED' && break
  i=$((i + 1))
  sleep 1
done

iw "$IF" link
ip -4 addr flush dev "$IF" 2>/dev/null || true
dhcpcd -n "$IF" 2>&1 | tail -10 || udhcpc -i "$IF" -n -q -t 8 -A 1

# quiet BT RF while WiFi settles
hciconfig hci0 up 2>/dev/null || true
bluetoothctl power on >/dev/null 2>&1 || true

sleep 3
echo ====
iw "$IF" link
ip -4 -o addr show "$IF"
echo "deauth_recent=$(dmesg | grep -c 'DEAUTH_IND' || true)"
bluetoothctl show | grep -E 'Powered|Name'
