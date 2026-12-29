#!/usr/bin/env sh
# NetworkManager / BlueZ helper subcommands for services/Network.qml.
set -u

cmd="${1:-}"
shift || true

wifi_qr_esc() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/;/\\;/g; s/,/\\,/g; s/:/\\:/g; s/"/\\"/g'
}

find_wifi_uuid_by_ssid() {
    target="$1"
    [ -n "$target" ] || return 1
    nmcli -t -f UUID,TYPE con show 2>/dev/null | awk -F: '$2=="802-11-wireless"{print $1}' | while IFS= read -r uuid; do
        [ -n "$uuid" ] || continue
        cssid=$(nmcli -g 802-11-wireless.ssid con show "$uuid" 2>/dev/null || true)
        if [ "$cssid" = "$target" ]; then
            printf '%s\n' "$uuid"
            break
        fi
    done
}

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
    wifi-info)
        command -v nmcli >/dev/null 2>&1 || { echo 'NO_NM'; exit 0; }
        active_dev=$(nmcli -t -f DEVICE,TYPE,STATE dev status 2>/dev/null | awk -F: '$2=="wifi" && $3~/^connected/{print $1; exit}')
        [ -n "$active_dev" ] || exit 0
        uuid=$(nmcli -t -f GENERAL.CON-UUID dev show "$active_dev" 2>/dev/null | cut -d: -f2- | head -n1)
        gw=$(nmcli -t -f IP4.GATEWAY dev show "$active_dev" 2>/dev/null | cut -d: -f2- | head -n1)
        dns=$(nmcli -t -f IP4.DNS dev show "$active_dev" 2>/dev/null | cut -d: -f2- | paste -sd ', ' -)
        mac=$(nmcli -t -f GENERAL.HWADDR dev show "$active_dev" 2>/dev/null | cut -d: -f2- | head -n1)
        line=$(nmcli -t -f IN-USE,FREQ,RATE,CHAN,SECURITY dev wifi list --rescan no 2>/dev/null | awk -F: '$1=="*"{print; exit}')
        freq=$(printf '%s' "$line" | cut -d: -f2)
        rate=$(printf '%s' "$line" | cut -d: -f3)
        sec=$(printf '%s' "$line" | cut -d: -f5)
        fnum=$(printf '%s' "$freq" | awk '{print $1+0}')
        band=""
        if [ "$fnum" -ge 5900 ] 2>/dev/null; then band="6 GHz"
        elif [ "$fnum" -ge 4900 ] 2>/dev/null; then band="5 GHz"
        elif [ "$fnum" -ge 2400 ] 2>/dev/null; then band="2.4 GHz"
        fi
        printf 'UUID:%s\nBAND:%s\nFREQ:%s\nRATE:%s\nSEC:%s\nGW:%s\nDNS:%s\nMAC:%s\n' \
            "$uuid" "$band" "$freq" "$rate" "$sec" "$gw" "$dns" "$mac"
        ;;
    wifi-list)
        command -v nmcli >/dev/null 2>&1 || { echo 'NO_NM'; exit 0; }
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
        command -v nmcli >/dev/null 2>&1 || { echo "Error: nmcli not installed" >&2; exit 1; }
        ssid="${1:-}"
        [ -n "$ssid" ] || { echo "Error: Missing SSID" >&2; exit 2; }
        uuid=$(find_wifi_uuid_by_ssid "$ssid" || true)
        if [ -n "$uuid" ]; then
            timeout 20 nmcli con up uuid "$uuid"
        else
            timeout 20 nmcli dev wifi connect "$ssid"
        fi
        ;;
    wifi-connect-pw)
        command -v nmcli >/dev/null 2>&1 || { echo "Error: nmcli not installed" >&2; exit 1; }
        ssid="${1:-}"
        [ -n "$ssid" ] || { echo "Error: Missing SSID" >&2; exit 2; }
        pw=""
        IFS= read -r pw || true
        pwfile=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/.dotz-nm-pw.XXXXXX")
        trap 'rm -f "$pwfile"' EXIT INT TERM
        chmod 600 "$pwfile"
        printf '802-11-wireless-security.psk:%s\n' "$pw" > "$pwfile"
        uuid=$(find_wifi_uuid_by_ssid "$ssid" || true)
        if [ -n "$uuid" ]; then
            timeout 20 nmcli con up uuid "$uuid" passwd-file "$pwfile"
        else
            dev=$(nmcli -t -f DEVICE,TYPE dev status 2>/dev/null | awk -F: '$2=="wifi"{print $1; exit}')
            if [ -n "$dev" ]; then
                nmcli con add type wifi ifname "$dev" con-name "$ssid" ssid "$ssid" wifi-sec.key-mgmt wpa-psk >/dev/null 2>&1 || true
                timeout 20 nmcli con up "$ssid" passwd-file "$pwfile"
            else
                timeout 20 nmcli dev wifi connect "$ssid" password "$pw"
            fi
        fi
        ;;
    wifi-hidden)
        command -v nmcli >/dev/null 2>&1 || { echo "Error: nmcli not installed" >&2; exit 1; }
        ssid="${1:-}"
        sec="${2:-wpa}"
        [ -n "$ssid" ] || { echo "Error: Missing hidden SSID" >&2; exit 2; }
        pw=""
        if [ "$sec" != "open" ]; then
            IFS= read -r pw || true
            pwfile=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/.dotz-nm-pw.XXXXXX")
            trap 'rm -f "$pwfile"' EXIT INT TERM
            chmod 600 "$pwfile"
            printf '802-11-wireless-security.psk:%s\n' "$pw" > "$pwfile"
            dev=$(nmcli -t -f DEVICE,TYPE dev status 2>/dev/null | awk -F: '$2=="wifi"{print $1; exit}')
            if [ -n "$dev" ]; then
                nmcli con add type wifi ifname "$dev" con-name "$ssid" ssid "$ssid" 802-11-wireless.hidden yes wifi-sec.key-mgmt wpa-psk >/dev/null 2>&1 || true
                timeout 20 nmcli con up "$ssid" passwd-file "$pwfile"
            else
                timeout 20 nmcli dev wifi connect "$ssid" hidden yes password "$pw"
            fi
        else
            timeout 20 nmcli dev wifi connect "$ssid" hidden yes
        fi
        ;;
    wifi-forget)
        command -v nmcli >/dev/null 2>&1 || { echo "Error: nmcli not installed" >&2; exit 1; }
        target="${1:-}"
        [ -n "$target" ] || { echo "Error: Missing profile or SSID" >&2; exit 2; }
        # Delete by UUID directly if given, otherwise match ALL saved profiles whose SSID equals $target!
        deleted=0
        case "$target" in
            ????????-????-????-????-????????????)
                if nmcli con delete uuid "$target" >/dev/null 2>&1; then
                    deleted=1
                fi
                ;;
        esac
        if [ "$deleted" -eq 0 ]; then
            nmcli -t -f UUID,TYPE con show 2>/dev/null | awk -F: '$2=="802-11-wireless"{print $1}' | while IFS= read -r uuid; do
                [ -n "$uuid" ] || continue
                cssid=$(nmcli -g 802-11-wireless.ssid con show "$uuid" 2>/dev/null || true)
                if [ "$cssid" = "$target" ]; then
                    nmcli con delete uuid "$uuid" >/dev/null 2>&1 || true
                fi
            done
        fi
        ;;
    wifi-qr-payload)
        command -v nmcli >/dev/null 2>&1 || exit 1
        ssid="${1:-}"
        [ -n "$ssid" ] || exit 2
        uuid=$(find_wifi_uuid_by_ssid "$ssid" || true)
        [ -n "$uuid" ] || { echo "Error: Saved profile not found" >&2; exit 1; }
        key_mgmt=$(nmcli -g 802-11-wireless-security.key-mgmt con show "$uuid" 2>/dev/null || true)
        psk=""
        t="nopass"
        if [ -n "$key_mgmt" ] && [ "$key_mgmt" != "none" ]; then
            t="WPA"
            psk=$(nmcli -s -g 802-11-wireless-security.psk con show "$uuid" 2>/dev/null || true)
        fi
        es=$(wifi_qr_esc "$ssid")
        ep=$(wifi_qr_esc "$psk")
        if [ "$t" = "nopass" ]; then
            printf 'WIFI:T:nopass;S:%s;;' "$es"
        else
            printf 'WIFI:T:WPA;S:%s;P:%s;;' "$es" "$ep"
        fi
        ;;
    wifi-disconnect)
        command -v nmcli >/dev/null 2>&1 || { echo "Error: nmcli not installed" >&2; exit 1; }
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
        timeout 2 bluetoothctl devices Connected 2>/dev/null | while IFS= read -r line; do
            mac=$(printf '%s' "$line" | awk '{print $2}')
            name=$(printf '%s' "$line" | cut -d' ' -f3-)
            info=$(timeout 2 bluetoothctl info "$mac" 2>/dev/null || true)
            icon=$(printf '%s\n' "$info" | awk -F': ' '/Icon:/{print $2; exit}' | tr -d '\r')
            bat=$(printf '%s\n' "$info" | awk -F'[()]' '/Battery Percentage:/{print $2; exit}' | tr -d '\r')
            printf 'C|%s|%s|%s|%s\n' "$mac" "$icon" "${bat:--1}" "$name"
        done
        timeout 2 bluetoothctl devices Paired 2>/dev/null | while IFS= read -r line; do
            mac=$(printf '%s' "$line" | awk '{print $2}')
            name=$(printf '%s' "$line" | cut -d' ' -f3-)
            printf 'P|%s||-1|%s\n' "$mac" "$name"
        done
        timeout 2 bluetoothctl devices 2>/dev/null | while IFS= read -r line; do
            mac=$(printf '%s' "$line" | awk '{print $2}')
            name=$(printf '%s' "$line" | cut -d' ' -f3-)
            printf 'A|%s||-1|%s\n' "$mac" "$name"
        done
        ;;
    bt-toggle)
        command -v bluetoothctl >/dev/null 2>&1 || { echo "Error: bluetoothctl not installed" >&2; exit 1; }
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
    bt-forget)
        command -v bluetoothctl >/dev/null 2>&1 || { echo "Error: bluetoothctl not installed" >&2; exit 1; }
        mac="${1:-}"
        [ -n "$mac" ] || exit 2
        timeout 10 bluetoothctl remove "$mac"
        ;;
    *)
        echo "usage: net-ctl.sh <status|wifi-info|wifi-list|wifi-connect|wifi-connect-pw|wifi-hidden|wifi-forget|wifi-qr-payload|wifi-disconnect|bt-status|bt-list|bt-toggle|bt-forget>" >&2
        exit 2
        ;;
esac
