#!/usr/bin/env sh
# NetworkManager / BlueZ helper subcommands for services/Network.qml.
set -u

cmd="${1:-}"
shift || true

case "$cmd" in
    status)
        command -v nmcli >/dev/null 2>&1 || { echo 'NO_NM'; exit 0; }
        echo "WIFI:$(nmcli radio wifi 2>/dev/null)"
        nmcli -t -f DEVICE,TYPE,STATE,CONNECTION dev status 2>/dev/null
        sig=$(nmcli -t -f IN-USE,SIGNAL dev wifi 2>/dev/null | awk -F: '$1=="*"{print $2; exit}')
        echo "SIG:${sig:-0}"
        ip=""
        active_dev=$(nmcli -t -f DEVICE,TYPE,STATE dev status 2>/dev/null | awk -F: '($2=="wifi" || $2=="ethernet") && $3~/^connected/{print $1; exit}')
        if [ -n "$active_dev" ]; then
            ip=$(nmcli -t -f IP4.ADDRESS dev show "$active_dev" 2>/dev/null | head -n1 | cut -d: -f2 | cut -d/ -f1)
        fi
        echo "IP:${ip}"
        ;;
    wifi-list)
        flag="--rescan no"
        [ "${1:-0}" = "1" ] && flag="--rescan yes"
        nmcli -t -f UUID,TYPE con show 2>/dev/null | awk -F: '$2=="802-11-wireless"{print $1}' | while IFS= read -r uuid; do
            [ -n "$uuid" ] || continue
            cssid=$(nmcli -g 802-11-wireless.ssid con show "$uuid" 2>/dev/null || true)
            [ -n "$cssid" ] && printf 'SAVED:%s\n' "$cssid"
        done
        # shellcheck disable=SC2086
        nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID dev wifi list $flag 2>/dev/null
        ;;
    wifi-connect)
        ssid="${1:-}"
        [ -n "$ssid" ] || { echo "Error: Missing SSID" >&2; exit 2; }
        # First match ANY saved profile whose 802-11-wireless.ssid equals $ssid
        # (handles auto-suffixed profiles like "mz3 1" for SSID "mz3"!).
        matched=""
        while IFS= read -r cname; do
            [ -n "$cname" ] || continue
            cssid=$(nmcli -g 802-11-wireless.ssid con show "$cname" 2>/dev/null || true)
            if [ "$cssid" = "$ssid" ]; then
                matched="$cname"
                break
            fi
        done <<EOF
$(nmcli -t -f NAME,TYPE con show 2>/dev/null | awk -F: '$2=="802-11-wireless"{print $1}')
EOF
        if [ -n "$matched" ]; then
            timeout 20 nmcli con up "$matched"
        else
            timeout 20 nmcli dev wifi connect "$ssid"
        fi
        ;;
    wifi-disconnect)
        dev=$(nmcli -t -f DEVICE,TYPE,STATE dev status 2>/dev/null | awk -F: '$2=="wifi" && $3~/^connected/{print $1; exit}')
        if [ -z "$dev" ]; then
            dev=$(nmcli -t -f DEVICE,TYPE dev status 2>/dev/null | awk -F: '$2=="wifi"{print $1; exit}')
        fi
        [ -n "$dev" ] || { echo "Error: No Wi-Fi device found" >&2; exit 1; }
        timeout 10 nmcli dev disconnect "$dev"
        ;;
    bt-status)
        command -v bluetoothctl >/dev/null 2>&1 || { echo 'NO_BT'; exit 0; }
        systemctl is-active -q bluetooth 2>/dev/null || { echo 'BT_DOWN'; exit 0; }
        timeout 2 bluetoothctl show 2>/dev/null | awk '/Powered:/{print "PWR:"$2; exit}'
        conn=$(timeout 2 bluetoothctl devices Connected 2>/dev/null | wc -l)
        echo "CONN:${conn}"
        ;;
    bt-list)
        command -v bluetoothctl >/dev/null 2>&1 || exit 0
        systemctl is-active -q bluetooth 2>/dev/null || exit 0
        timeout 2 bluetoothctl devices Connected 2>/dev/null | sed 's/^Device /C|/'
        timeout 2 bluetoothctl devices Paired 2>/dev/null | sed 's/^Device /P|/'
        timeout 2 bluetoothctl devices 2>/dev/null | sed 's/^Device /A|/'
        ;;
    bt-toggle)
        mac="${1:-}"
        state="${2:-disconnected}"
        [ -n "$mac" ] || exit 2
        if [ "$state" = "connected" ]; then
            timeout 15 bluetoothctl disconnect "$mac"
        else
            timeout 15 bluetoothctl pair "$mac" >/dev/null 2>&1 || true
            timeout 15 bluetoothctl trust "$mac" >/dev/null 2>&1 || true
            timeout 15 bluetoothctl connect "$mac"
        fi
        ;;
    *)
        echo "usage: net-ctl.sh <status|wifi-list|wifi-connect|wifi-disconnect|bt-status|bt-list|bt-toggle>" >&2
        exit 2
        ;;
esac
