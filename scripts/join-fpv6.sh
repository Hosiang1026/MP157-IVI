#!/bin/sh
IF=wlan0
SSID=FPV6
PSK=tamagawa
CONF=/etc/wpa_supplicant.conf
APP=/root/.config/MP157/ivi-shell.conf

# stop anything that may rewrite HOWE back
killall -q wpa_supplicant udhcpc 2>/dev/null
dhcpcd -k "$IF" 2>/dev/null || true
sleep 1
ip link set "$IF" up
iw "$IF" set power_save off 2>/dev/null || true

if command -v wpa_passphrase >/dev/null 2>&1; then
  BODY=$(wpa_passphrase "$SSID" "$PSK")
else
  BODY=$(printf 'network={\n\tssid="%s"\n\tpsk="%s"\n}\n' "$SSID" "$PSK")
fi

cat > "$CONF" <<EOF
ctrl_interface=/var/run/wpa_supplicant
ap_scan=1
update_config=0
bgscan=""
$BODY
EOF

# keep IVI from writing HOWE back
if [ -f "$APP" ]; then
  sed -i "s/^wifiSsid=.*/wifiSsid=$SSID/" "$APP"
  sed -i "s/^wifiPassword=.*/wifiPassword=$PSK/" "$APP"
  grep -q '^wifiSsid=' "$APP" || echo "wifiSsid=$SSID" >> "$APP"
  grep -q '^wifiPassword=' "$APP" || echo "wifiPassword=$PSK" >> "$APP"
fi

rm -f /var/run/wpa_supplicant/"$IF"
mkdir -p /var/run/wpa_supplicant
wpa_supplicant -B -i "$IF" -c "$CONF" -D nl80211,wext

i=1
while [ "$i" -le 30 ]; do
  iw "$IF" set power_save off 2>/dev/null || true
  ST=$(wpa_cli -i "$IF" status 2>/dev/null || true)
  echo "t=$i $(echo "$ST" | grep -E 'wpa_state=|ssid=' | tr '\n' ' ')"
  echo "$ST" | grep -q 'wpa_state=COMPLETED' && break
  i=$((i + 1))
  sleep 1
done

echo '--- conf ---'
cat "$CONF"
iw "$IF" link
ip -4 addr flush dev "$IF" 2>/dev/null || true
dhcpcd -n "$IF" 2>&1 | tail -8 || udhcpc -i "$IF" -n -q -t 8 -A 1
sleep 2
echo ====
iw "$IF" link
ip -4 -o addr show "$IF"
hciconfig hci0 up 2>/dev/null || true
bluetoothctl power on >/dev/null 2>&1 || true
bluetoothctl show | grep -E 'Powered|Name'
