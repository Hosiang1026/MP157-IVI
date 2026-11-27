#!/bin/sh
IF=wlan0
CONF=/etc/wpa_supplicant.conf
APP=/root/.config/MP157/ivi-shell.conf
SSID=HOWE-LTE-5G
PSK=18022618864

killall -q wpa_supplicant udhcpc wifi-bt-keepalive wifi-howe-keepalive.sh 2>/dev/null || true
dhcpcd -k "$IF" 2>/dev/null || true
sleep 1
ip link set "$IF" up
iw "$IF" set power_save off 2>/dev/null || true
iwconfig "$IF" power off 2>/dev/null || true

mkdir -p /root/.config/MP157
touch "$APP"
grep -v -E '^(wifiSsid|wifiPassword)=' "$APP" > /tmp/ivi-shell.conf.new || true
printf 'wifiSsid=%s\nwifiPassword=%s\n' "$SSID" "$PSK" >> /tmp/ivi-shell.conf.new
mv /tmp/ivi-shell.conf.new "$APP"

cat > "$CONF" <<EOF
ctrl_interface=/var/run/wpa_supplicant
ap_scan=1
update_config=0
bgscan=""

network={
	ssid="$SSID"
	psk="$PSK"
	key_mgmt=WPA-PSK
	priority=100
	scan_ssid=1
}
EOF
chmod 600 "$CONF"

rm -f /var/run/wpa_supplicant/"$IF"
mkdir -p /var/run/wpa_supplicant
wpa_supplicant -B -i "$IF" -c "$CONF" -D nl80211,wext

i=1
while [ "$i" -le 35 ]; do
  iw "$IF" set power_save off 2>/dev/null || true
  ST=$(wpa_cli -i "$IF" status 2>/dev/null || true)
  echo "t=$i $(echo "$ST" | grep -E 'wpa_state=|ssid=' | tr '\n' ' ')"
  echo "$ST" | grep -q 'wpa_state=COMPLETED' && break
  i=$((i + 1))
  sleep 1
done

iw "$IF" link
ip -4 addr flush dev "$IF" 2>/dev/null || true
udhcpc -i "$IF" -n -q -t 8 -A 1 2>&1 | tail -8 || dhcpcd -n "$IF" 2>&1 | tail -8

hciconfig hci0 up 2>/dev/null || true
bluetoothctl power on >/dev/null 2>&1 || true

mkdir -p /opt/ivi
cat > /opt/ivi/wifi-howe-keepalive.sh <<'KEEP'
#!/bin/sh
IF=wlan0
while true; do
  iw "$IF" set power_save off 2>/dev/null || true
  iwconfig "$IF" power off 2>/dev/null || true
  if ! hciconfig hci0 2>/dev/null | grep -q 'UP RUNNING'; then
    hciconfig hci0 up 2>/dev/null || true
  fi
  if ! grep -q 'HOWE-LTE-5G' /etc/wpa_supplicant.conf 2>/dev/null; then
    cat > /etc/wpa_supplicant.conf <<'WPA'
ctrl_interface=/var/run/wpa_supplicant
ap_scan=1
update_config=0
bgscan=""

network={
	ssid="HOWE-LTE-5G"
	psk="18022618864"
	key_mgmt=WPA-PSK
	priority=100
	scan_ssid=1
}
WPA
    killall -q wpa_supplicant 2>/dev/null
    sleep 1
    wpa_supplicant -B -i "$IF" -c /etc/wpa_supplicant.conf -D nl80211,wext
    sleep 2
  fi
  ST=$(wpa_cli -i "$IF" status 2>/dev/null | grep wpa_state= | cut -d= -f2)
  if [ "$ST" != "COMPLETED" ]; then
    wpa_cli -i "$IF" reconnect >/dev/null 2>&1 || true
  else
    gw=$(ip -4 route show default dev "$IF" 2>/dev/null | awk '{print $3; exit}')
    [ -n "$gw" ] && ping -c 1 -W 1 "$gw" >/dev/null 2>&1
    if ! ip -4 addr show "$IF" 2>/dev/null | grep -q 'inet '; then
      udhcpc -i "$IF" -n -q -t 3 -A 1 >/dev/null 2>&1 || true
    fi
  fi
  sleep 6
done
KEEP
chmod +x /opt/ivi/wifi-howe-keepalive.sh
killall -q wifi-howe-keepalive.sh 2>/dev/null || true
nohup /opt/ivi/wifi-howe-keepalive.sh >/tmp/wifi-howe-keepalive.log 2>&1 &

sleep 2
echo ====
wpa_cli -i "$IF" status | grep -E 'ssid=|wpa_state=|ip_address='
iw "$IF" get power_save 2>/dev/null || true
iw "$IF" link
ip -4 -o addr show "$IF"
grep -E 'wifiSsid|wifiPassword' "$APP"
ps | grep -E 'wpa_supplicant|wifi-howe' | grep -v grep
