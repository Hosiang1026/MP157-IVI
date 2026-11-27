#!/bin/sh
# Stabilize AP6236 WiFi + Bluetooth on MP157
set -e
IF=wlan0
CONF=/etc/wpa_supplicant.conf
SSID=${1:-FPV6_5G}
PSK=${2:-tamagawa}

echo "== before =="
iw "$IF" link 2>/dev/null || true
iw "$IF" get power_save 2>/dev/null || true
hciconfig hci0 2>/dev/null | head -6 || true

killall -q wpa_supplicant udhcpc 2>/dev/null || true
dhcpcd -k "$IF" 2>/dev/null || true
sleep 1
ip link set "$IF" up

# WiFi power save off (AP6236 drops easily with PS on)
iw "$IF" set power_save off 2>/dev/null || true
# persist via iwconfig if available
iwconfig "$IF" power off 2>/dev/null || true

BODY=$(wpa_passphrase "$SSID" "$PSK")
{
  echo "ctrl_interface=/var/run/wpa_supplicant"
  echo "ap_scan=1"
  echo "update_config=0"
  echo "bgscan=\"\""
  echo
  echo "$BODY"
} > "$CONF"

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

iw "$IF" link
ip -4 addr flush dev "$IF" 2>/dev/null || true
dhcpcd -n "$IF" 2>&1 | tail -8 || udhcpc -i "$IF" -n -q -t 10 -A 1

# Bluetooth restore
hciconfig hci0 up 2>/dev/null || true
# reduce sniff aggressiveness a bit
hciconfig hci0 lm MASTER,ACCEPT 2>/dev/null || true
bluetoothctl <<'BT' >/dev/null 2>&1 || true
power on
pairable on
discoverable on
agent on
default-agent
BT

# keepalive: keep WiFi PS off + light ARP to gateway (CPE idle kick)
killall -q wifi-bt-keepalive 2>/dev/null || true
cat > /usr/local/bin/wifi-bt-keepalive <<'KEEP'
#!/bin/sh
IF=wlan0
while true; do
  iw "$IF" set power_save off 2>/dev/null || true
  if ! hciconfig hci0 2>/dev/null | grep -q 'UP RUNNING'; then
    hciconfig hci0 up 2>/dev/null || true
    bluetoothctl power on >/dev/null 2>&1 || true
  fi
  gw=$(ip -4 route show default dev "$IF" 2>/dev/null | awk '{print $3; exit}')
  [ -n "$gw" ] && ping -c 1 -W 1 "$gw" >/dev/null 2>&1
  sleep 15
done
KEEP
chmod +x /usr/local/bin/wifi-bt-keepalive
# run under a recognizable argv0 via exec wrapper name
ln -sf /usr/local/bin/wifi-bt-keepalive /usr/local/bin/wifi-bt-keepalive.sh
nohup /usr/local/bin/wifi-bt-keepalive >/tmp/wifi-bt-keepalive.log 2>&1 &

sleep 2
echo "== after =="
iw "$IF" get power_save 2>/dev/null || true
iw "$IF" link
ip -4 -o addr show "$IF"
hciconfig hci0 | head -8
bluetoothctl show 2>/dev/null | grep -E 'Powered|Discoverable|Pairable'
echo "deauth_recent=$(dmesg | grep -c DEAUTH_IND || true)"
ps | grep -E 'wifi-bt-keepalive|wpa_supplicant|bluetoothd' | grep -v grep
