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
        ip=$(nmcli -t -f IP4.ADDRESS dev show 2>/dev/null | head -n1 | cut -d: -f2 | cut -d/ -f1)
        echo "IP:${ip}"
        ;;
    wifi-list)
        flag="--rescan no"
        [ "${1:-0}" = "1" ] && flag="--rescan yes"
        nmcli -t -f NAME,TYPE con show 2>/dev/null | awk -F: '$2=="802-11-wireless"{print "SAVED:"$1}'
        # shellcheck disable=SC2086
        nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID dev wifi list $flag 2>/dev/null
        ;;
    wifi-connect)
        ssid="${1:-}"
        [ -n "$ssid" ] || exit 2
        nmcli con up "$ssid" 2>/dev/null || nmcli dev wifi connect "$ssid"
        ;;
    wifi-disconnect)
        dev=$(nmcli -t -f DEVICE,TYPE dev status 2>/dev/null | awk -F: '$2=="wifi"{print $1; exit}')
        [ -n "$dev" ] && nmcli dev disconnect "$dev"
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
            bluetoothctl disconnect "$mac"
        else
            bluetoothctl pair "$mac" >/dev/null 2>&1 || true
            bluetoothctl trust "$mac" >/dev/null 2>&1 || true
            bluetoothctl connect "$mac"
        fi
        ;;
    *)
        echo "usage: net-ctl.sh <status|wifi-list|wifi-connect|wifi-disconnect|bt-status|bt-list|bt-toggle>" >&2
        exit 2
        ;;
esac
