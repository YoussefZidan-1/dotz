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

    readonly property string ctlScript: Qt.resolvedUrl("../scripts/net-ctl.sh").toString().replace(/^file:\/\//, "")

    function refreshAll() {
        root.refreshStatus()
        root.scanWifi(false)
        root.refreshBt()
    }

    Process {
        id: statusProc
        command: ["sh", root.ctlScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                const wasAvail = root.nmAvailable
                if (!raw || raw === "NO_NM") { root.nmAvailable = false; return }
                root.nmAvailable = true
                if (!wasAvail && root.activePanel) root.scanWifi(false)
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
        wifiListProc.command = ["sh", root.ctlScript, "wifi-list", rescan ? "1" : "0"]
        wifiListProc.running = true
    }

    Process {
        id: wifiActProc
        stdout: StdioCollector {
            onStreamFinished: {
                const s = (this.text || "").trim()
                if (s.indexOf("Error:") !== -1) root.wifiError = s.replace(/^Error:\s*/, "")
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const s = (this.text || "").trim()
                if (s) root.wifiError = s.replace(/^Error:\s*/, "")
            }
        }
        onExited: (code) => {
            wifiActWatchdog.stop()
            root.connectingSsid = ""
            if (code === 0) root.wifiError = ""
            root.refreshStatus()
            root.scanWifi(false)
            delayedRefresh.restart()
        }
    }

    Timer {
        id: wifiActWatchdog
        interval: 22000
        onTriggered: {
            if (wifiActProc.running) {
                wifiActProc.running = false
                root.connectingSsid = ""
                root.wifiError = "Network command timed out"
            }
        }
    }

    function _runWifiAction(cmd, connectingLabel) {
        if (wifiActProc.running) {
            wifiActProc.running = false
        }
        root.wifiError = ""
        root.connectingSsid = connectingLabel || ""
        wifiActProc.command = cmd
        wifiActProc.running = true
        wifiActWatchdog.restart()
    }

    function toggleWifi() {
        const next = root.wifiEnabled ? "off" : "on"
        root.wifiEnabled = !root.wifiEnabled
        root._runWifiAction(["nmcli", "radio", "wifi", next], "")
    }

    function connectWifi(ssid, password) {
        if (!ssid) return
        if (password && password.length > 0) {
            root._runWifiAction(["nmcli", "dev", "wifi", "connect", ssid, "password", password], ssid)
        } else {
            root._runWifiAction(["sh", root.ctlScript, "wifi-connect", ssid], ssid)
        }
    }

    function disconnectWifi() {
        root._runWifiAction(["sh", root.ctlScript, "wifi-disconnect"], "")
    }

    function forgetWifi(ssid) {
        if (!ssid) return
        root._runWifiAction(["nmcli", "con", "delete", ssid], "")
    }

    // ---------- Bluetooth (BlueZ via bluetoothctl) ----------
    Process {
        id: btStatusProc
        command: ["sh", root.ctlScript, "bt-status"]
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
        command: ["sh", root.ctlScript, "bt-list"]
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
        btActProc.command = ["sh", root.ctlScript, "bt-toggle", mac, connected ? "connected" : "disconnected"]
        btActProc.running = true
    }

    // ---------- Airplane mode & Night Light (night light delegated to Compositor!) ----------
    Process {
        id: miscProc
        command: [
            "sh", "-c",
            Compositor.nightLightCheckCmd +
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
        Compositor.setNightLight(next, 4200)
        delayedRefresh.restart()
    }

    Timer {
        id: delayedRefresh
        interval: 600
        onTriggered: root.refreshStatus()
    }
}
