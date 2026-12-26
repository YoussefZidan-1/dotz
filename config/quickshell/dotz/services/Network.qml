pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Native Wi-Fi (NetworkManager/nmcli), Bluetooth (BlueZ/bluetoothctl),
// Airplane mode (rfkill), and Night Light (hyprsunset) controller.
// Replaces `nm-applet` (~47 MB RSS!) with zero background daemons.
Singleton {
    id: root

    // Live connectivity state
    property bool nmAvailable: false
    property bool wifiEnabled: false
    property bool ethernetConnected: false
    property string connectedSsid: ""
    property int signal: 0
    property string ipAddress: ""
    property bool wifiScanning: false
    property string connectingSsid: ""
    property string wifiError: ""
    property var networks: []          // [{ ssid, signal, security, active, saved }]

    // Bluetooth state
    property bool btAvailable: false
    property bool btEnabled: false
    property bool btScanning: false
    property string btBusyMac: ""
    property var btDevices: []         // [{ mac, name, connected, paired }]
    property int btConnectedCount: 0

    // Quick toggle helpers
    property bool airplaneMode: false
    property bool nightLightOn: false
    property bool activePanel: false   // true while ControlCenter is open -> faster scan

    readonly property bool online: root.ethernetConnected || root.connectedSsid.length > 0

    // ---------- Light periodic status probe (0 heavy scans while idle!) ----------
    Timer {
        interval: root.activePanel ? 4000 : 25000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refreshStatus()
    }

    function refreshStatus() {
        if (!statusProc.running) statusProc.running = true
        if (root.activePanel) {
            if (!btStatusProc.running) btStatusProc.running = true
            if (!miscProc.running) miscProc.running = true
        }
    }

    function refreshAll() {
        root.refreshStatus()
        root.scanWifi(false)
        root.refreshBt()
    }

    Process {
        id: statusProc
        command: [
            "sh", "-c",
            "command -v nmcli >/dev/null 2>&1 || { echo 'NO_NM'; exit 0; }; " +
            "echo \"WIFI:$(nmcli radio wifi 2>/dev/null)\"; " +
            "nmcli -t -f DEVICE,TYPE,STATE,CONNECTION dev status 2>/dev/null; " +
            "SIG=$(nmcli -t -f IN-USE,SIGNAL dev wifi 2>/dev/null | awk -F: '$1==\"*\"{print $2; exit}'); " +
            "echo \"SIG:${SIG:-0}\"; " +
            "IP=$(nmcli -t -f IP4.ADDRESS dev show 2>/dev/null | head -n1 | cut -d: -f2 | cut -d/ -f1); " +
            "echo \"IP:${IP}\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw || raw === "NO_NM") { root.nmAvailable = false; return }
                root.nmAvailable = true
                let eth = false, ssid = "", sig = 0, ip = "", wOn = false
                const lines = raw.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const l = lines[i].trim()
                    if (l.startsWith("WIFI:")) wOn = (l.substr(5) === "enabled")
                    else if (l.startsWith("SIG:")) sig = parseInt(l.substr(4), 10) || 0
                    else if (l.startsWith("IP:")) ip = l.substr(3)
                    else {
                        const parts = l.split(":")
                        if (parts.length >= 4) {
                            const type = parts[1], st = parts[2], conn = parts.slice(3).join(":")
                            if (type === "ethernet" && st === "connected") eth = true
                            if (type === "wifi" && st === "connected" && conn) ssid = conn
                        }
                    }
                }
                root.wifiEnabled = wOn
                root.ethernetConnected = eth
                root.connectedSsid = ssid
                root.signal = sig
                root.ipAddress = ip
            }
        }
    }

    Process {
        id: wifiListProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiScanning = false
                const raw = (this.text || "").trim()
                if (!raw) { root.networks = []; return }
                const savedSet = {}
                const seen = {}
                const out = []
                const lines = raw.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const l = lines[i]
                    if (l.startsWith("SAVED:")) { savedSet[l.substr(6).trim()] = true; continue }
                    // Split from left carefully (SSID may contain escaped \:)
                    const cleaned = l.replace(/\\:/g, "\u0001")
                    const p = cleaned.split(":")
                    if (p.length < 4) continue
                    const active = (p[0] === "*")
                    const sig = parseInt(p[1], 10) || 0
                    const sec = (p[2] || "").replace(/\u0001/g, ":").trim()
                    const ssid = p.slice(3).join(":").replace(/\u0001/g, ":").trim()
                    if (!ssid) continue
                    const prev = seen[ssid]
                    if (prev && (prev.active || prev.signal >= sig)) continue
                    const entry = { ssid: ssid, signal: sig, security: sec, active: active, saved: !!savedSet[ssid] }
                    seen[ssid] = entry
                }
                for (const k in seen) out.push(seen[k])
                out.sort((a, b) => (b.active - a.active) || (b.saved - a.saved) || (b.signal - a.signal))
                root.networks = out
            }
        }
    }

    function scanWifi(rescan) {
        if (!root.nmAvailable || wifiListProc.running) return
        root.wifiScanning = true
        const flag = rescan ? "--rescan yes" : "--rescan no"
        wifiListProc.command = [
            "sh", "-c",
            "nmcli -t -f NAME,TYPE con show 2>/dev/null | awk -F: '$2==\"802-11-wireless\"{print \"SAVED:\"$1}'; " +
            "nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID dev wifi list " + flag + " 2>/dev/null"
        ]
        wifiListProc.running = true
    }

    Process {
        id: wifiActProc
        stdout: StdioCollector {
            onStreamFinished: {
                const s = (this.text || "").trim()
                if (s.indexOf("Error:") !== -1) root.wifiError = s
                else root.wifiError = ""
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const s = (this.text || "").trim()
                if (s) root.wifiError = s.replace(/^Error:\s*/, "")
            }
        }
        onExited: (code) => {
            root.connectingSsid = ""
            if (code === 0) root.wifiError = ""
            root.refreshStatus()
            root.scanWifi(false)
        }
    }

    function toggleWifi() {
        if (wifiActProc.running) return
        const next = root.wifiEnabled ? "off" : "on"
        root.wifiEnabled = !root.wifiEnabled
        wifiActProc.command = ["nmcli", "radio", "wifi", next]
        wifiActProc.running = true
    }

    function connectWifi(ssid, password) {
        if (!ssid || wifiActProc.running) return
        root.wifiError = ""
        root.connectingSsid = ssid
        if (password && password.length > 0) {
            wifiActProc.command = ["nmcli", "dev", "wifi", "connect", ssid, "password", password]
        } else {
            wifiActProc.command = ["sh", "-c", "nmcli con up \"$1\" 2>/dev/null || nmcli dev wifi connect \"$1\"", "sh", ssid]
        }
        wifiActProc.running = true
    }

    function disconnectWifi() {
        if (wifiActProc.running) return
        wifiActProc.command = ["sh", "-c", "DEV=$(nmcli -t -f DEVICE,TYPE dev status | awk -F: '$2==\"wifi\"{print $1; exit}'); [ -n \"$DEV\" ] && nmcli dev disconnect \"$DEV\""]
        wifiActProc.running = true
    }

    function forgetWifi(ssid) {
        if (!ssid || wifiActProc.running) return
        wifiActProc.command = ["nmcli", "con", "delete", ssid]
        wifiActProc.running = true
    }

    // ---------- Bluetooth (BlueZ via bluetoothctl) ----------
    Process {
        id: btStatusProc
        command: [
            "sh", "-c",
            "command -v bluetoothctl >/dev/null 2>&1 || { echo 'NO_BT'; exit 0; }; " +
            "systemctl is-active -q bluetooth 2>/dev/null || { echo 'BT_DOWN'; exit 0; }; " +
            "timeout 2 bluetoothctl show 2>/dev/null | awk '/Powered:/{print \"PWR:\"$2; exit}'; " +
            "echo \"CONN:$(timeout 2 bluetoothctl devices Connected 2>/dev/null | wc -l)\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw || raw === "NO_BT") { root.btAvailable = false; root.btEnabled = false; root.btConnectedCount = 0; return }
                if (raw === "BT_DOWN") { root.btAvailable = true; root.btEnabled = false; root.btConnectedCount = 0; return }
                let hasPwr = false, on = false, cc = 0
                raw.split("\n").forEach(l => {
                    if (l.startsWith("PWR:")) { hasPwr = true; on = (l.substr(4).trim() === "yes") }
                    else if (l.startsWith("CONN:")) cc = parseInt(l.substr(5), 10) || 0
                })
                root.btAvailable = hasPwr
                root.btEnabled = on
                root.btConnectedCount = cc
            }
        }
    }

    Process {
        id: btListProc
        command: [
            "sh", "-c",
            "command -v bluetoothctl >/dev/null 2>&1 || exit 0; " +
            "systemctl is-active -q bluetooth 2>/dev/null || exit 0; " +
            "timeout 2 bluetoothctl devices Connected 2>/dev/null | sed 's/^Device /C|/'; " +
            "timeout 2 bluetoothctl devices Paired 2>/dev/null | sed 's/^Device /P|/'; " +
            "timeout 2 bluetoothctl devices 2>/dev/null | sed 's/^Device /A|/'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) { root.btDevices = []; return }
                const map = {}
                raw.split("\n").forEach(l => {
                    const tag = l.charAt(0)
                    const rest = l.substr(2)
                    const sp = rest.indexOf(" ")
                    if (sp < 1) return
                    const mac = rest.substr(0, sp).trim()
                    const name = rest.substr(sp + 1).trim()
                    if (!mac || !name) return
                    if (!map[mac]) map[mac] = { mac: mac, name: name, connected: false, paired: false }
                    if (tag === "C") { map[mac].connected = true; map[mac].paired = true }
                    if (tag === "P") map[mac].paired = true
                })
                const out = []
                for (const m in map) out.push(map[m])
                out.sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))
                root.btDevices = out
            }
        }
    }

    Process {
        id: btActProc
        onExited: {
            root.btBusyMac = ""
            root.refreshStatus()
            root.refreshBt()
        }
    }

    function refreshBt() {
        if (!btListProc.running) btListProc.running = true
    }

    function toggleBt() {
        if (btActProc.running) return
        const next = root.btEnabled ? "off" : "on"
        root.btEnabled = !root.btEnabled
        btActProc.command = ["bluetoothctl", "power", next]
        btActProc.running = true
    }

    function scanBt() {
        if (root.btScanning || !root.btEnabled) return
        root.btScanning = true
        Quickshell.execDetached(["sh", "-c", "bluetoothctl --timeout 5 scan on >/dev/null 2>&1"])
        btScanDone.restart()
    }

    Timer {
        id: btScanDone
        interval: 5200
        onTriggered: {
            root.btScanning = false
            root.refreshBt()
        }
    }

    function toggleBtDevice(mac, connected) {
        if (!mac || btActProc.running) return
        root.btBusyMac = mac
        btActProc.command = ["sh", "-c", connected ? "bluetoothctl disconnect \"$1\"" : "bluetoothctl pair \"$1\" >/dev/null 2>&1; bluetoothctl trust \"$1\" >/dev/null 2>&1; bluetoothctl connect \"$1\"", "sh", mac]
        btActProc.running = true
    }

    // ---------- Airplane mode & Night Light ----------
    Process {
        id: miscProc
        command: [
            "sh", "-c",
            "pgrep -x hyprsunset >/dev/null 2>&1 && echo 'NIGHT:1' || echo 'NIGHT:0'; " +
            "if command -v rfkill >/dev/null 2>&1; then rfkill list 2>/dev/null | grep -q 'Soft blocked: yes' && echo 'AIR:1' || echo 'AIR:0'; else echo 'AIR:0'; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                raw.split("\n").forEach(l => {
                    if (l.startsWith("NIGHT:")) root.nightLightOn = (l.substr(6) === "1")
                    if (l.startsWith("AIR:")) root.airplaneMode = (l.substr(4) === "1")
                })
            }
        }
    }

    function toggleAirplane() {
        const next = !root.airplaneMode
        root.airplaneMode = next
        Quickshell.execDetached(["sh", "-c", next ? "rfkill block all" : "rfkill unblock all"])
        delayedRefresh.restart()
    }

    function toggleNightLight() {
        const next = !root.nightLightOn
        root.nightLightOn = next
        Quickshell.execDetached(["sh", "-c", next ? "command -v hyprsunset >/dev/null && ! pgrep -x hyprsunset >/dev/null && setsid -f hyprsunset -t 4200 >/dev/null 2>&1" : "pkill -x hyprsunset >/dev/null 2>&1"])
        delayedRefresh.restart()
    }

    Timer {
        id: delayedRefresh
        interval: 600
        onTriggered: root.refreshStatus()
    }
}
