pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Native Wi-Fi (NetworkManager/nmcli), Bluetooth (BlueZ/bluetoothctl),
// Airplane mode (rfkill with prior-state restore), and Night Light (hyprsunset) controller.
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
    property var wifiInfo: ({})        // { uuid, band, freq, rate, sec, gw, dns, mac }

    // Bluetooth state
    property bool btAvailable: false
    property bool btEnabled: false
    property bool btScanning: false
    property int btScanRemainingSec: 0
    property string btBusyMac: ""
    property string btError: ""
    property var btDevices: []         // [{ mac, name, icon, battery, connected, paired }]
    property int btConnectedCount: 0

    // Quick toggle helpers
    property bool airplaneMode: false
    property bool _prevWifiBeforeAir: true
    property bool _prevBtBeforeAir: false
    property bool nightLightOn: false
    property int nightLightTemp: 4200
    property bool activePanel: false   // true while ControlCenter is open -> faster scan

    readonly property bool online: root.ethernetConnected || root.connectedSsid.length > 0

    // Event-driven NetworkManager monitor: 0% CPU and 0 wakeups when idle!
    Process {
        id: nmMonitor
        command: ["nmcli", "monitor"]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: () => {
                nmDebounce.restart()
            }
        }
        onExited: (code) => {
            if (code !== 127 && !nmRetry.running) nmRetry.restart()
        }
    }

    Timer { id: nmDebounce; interval: 220; onTriggered: root.refreshStatus() }
    Timer { id: nmRetry; interval: 15000; onTriggered: { if (!nmMonitor.running) nmMonitor.running = true } }

    onActivePanelChanged: {
        if (!activePanel) {
            root.networks = []
            root.btDevices = []
        } else {
            root.refreshStatus()
        }
    }

    Component.onCompleted: root.refreshStatus()

    // Fallback poll only while ControlCenter is open or if nmcli monitor isn't running
    Timer {
        interval: root.activePanel ? 4000 : 60000
        repeat: true
        running: root.activePanel || !nmMonitor.running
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

    function refreshWifiInfo() {
        if (!root.nmAvailable || !root.connectedSsid) {
            root.wifiInfo = ({})
            return
        }
        if (wifiInfoProc.running) return
        wifiInfoProc.running = true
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
                if (!ssid) root.wifiInfo = ({})
            }
        }
    }

    Process {
        id: wifiInfoProc
        command: ["sh", root.ctlScript, "wifi-info"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw || raw === "NO_NM") { root.wifiInfo = ({}); return }
                const info = {}
                raw.split("\n").forEach(l => {
                    const idx = l.indexOf(":")
                    if (idx > 0) info[l.slice(0, idx).toLowerCase()] = l.slice(idx + 1).trim()
                })
                root.wifiInfo = info
            }
        }
    }

    Process {
        id: wifiListProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiScanning = false
                const raw = (this.text || "").trim()
                if (!raw || raw === "NO_NM") { root.networks = []; return }
                const savedSet = {}
                const seen = {}
                const out = []
                const lines = raw.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const l = lines[i]
                    if (l.startsWith("SAVED:")) { savedSet[l.substr(6).trim()] = true; continue }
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
                    seen[ssid] = { ssid: ssid, signal: sig, security: sec, active: active, saved: !!savedSet[ssid] }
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
        property string pendingInput: ""
        stdinEnabled: false
        onStarted: {
            if (wifiActProc.pendingInput.length > 0) {
                wifiActProc.write(wifiActProc.pendingInput + "\n")
                wifiActProc.pendingInput = ""
            }
            wifiActProc.stdinEnabled = false
        }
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
            wifiActProc.pendingInput = ""
            wifiActProc.stdinEnabled = false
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

    function _runWifiAction(cmd, connectingLabel, stdinSecret) {
        if (wifiActProc.running) wifiActProc.running = false
        root.wifiError = ""
        root.connectingSsid = connectingLabel || ""
        if (stdinSecret !== undefined && stdinSecret !== null && String(stdinSecret).length > 0) {
            wifiActProc.pendingInput = String(stdinSecret)
            wifiActProc.stdinEnabled = true
        } else {
            wifiActProc.pendingInput = ""
            wifiActProc.stdinEnabled = false
        }
        wifiActProc.command = cmd
        wifiActProc.running = true
        wifiActWatchdog.restart()
    }

    function toggleWifi() {
        const next = root.wifiEnabled ? "off" : "on"
        root.wifiEnabled = !root.wifiEnabled
        root._runWifiAction(["nmcli", "radio", "wifi", next], "", null)
    }

    function connectWifi(ssid, password) {
        if (!ssid) return
        if (password && password.length > 0) {
            // Pipe password via stdin so it never appears in /proc/<pid>/cmdline!
            root._runWifiAction(["sh", root.ctlScript, "wifi-connect-pw", ssid], ssid, password)
        } else {
            root._runWifiAction(["sh", root.ctlScript, "wifi-connect", ssid], ssid, null)
        }
    }

    function connectHiddenWifi(ssid, security, password) {
        const s = String(ssid || "").trim()
        if (!s) return
        const sec = security === "open" ? "open" : "wpa"
        root._runWifiAction(["sh", root.ctlScript, "wifi-hidden", s, sec], s, sec === "open" ? null : String(password || ""))
    }

    function disconnectWifi() {
        root._runWifiAction(["sh", root.ctlScript, "wifi-disconnect"], "", null)
    }

    function forgetWifi(uuidOrSsid) {
        if (!uuidOrSsid) return
        root._runWifiAction(["sh", root.ctlScript, "wifi-forget", String(uuidOrSsid)], "", null)
    }

    // Read saved Wi-Fi QR payload on stdout and pipe straight into Clipboard.generateQr() stdin!
    property var _qrCb: null
    Process {
        id: wifiQrProc
        stdout: StdioCollector {
            onStreamFinished: {
                const payload = (this.text || "").trim()
                const cb = root._qrCb
                root._qrCb = null
                if (!cb) return
                if (!payload || payload.indexOf("WIFI:") !== 0) {
                    cb({ ok: false, error: "Could not read saved Wi-Fi credentials" })
                    return
                }
                Clipboard.generateQr(payload, cb)
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const err = (this.text || "").trim()
                if (err) root.wifiError = err.replace(/^Error:\s*/, "")
            }
        }
    }

    function generateWifiQr(ssid, cb) {
        if (!ssid || wifiQrProc.running) {
            if (cb) cb({ ok: false, error: "Busy" })
            return
        }
        root._qrCb = cb || null
        wifiQrProc.command = ["sh", root.ctlScript, "wifi-qr-payload", String(ssid)]
        wifiQrProc.running = true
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
                    const p = l.split("|")
                    if (p.length < 5) return
                    const tag = p[0]
                    const mac = p[1].trim()
                    const icon = p[2].trim()
                    const bat = parseInt(p[3], 10)
                    const name = p.slice(4).join("|").trim()
                    if (!mac || !name) return
                    if (!map[mac]) map[mac] = { mac: mac, name: name, icon: "", battery: -1, connected: false, paired: false }
                    if (icon) map[mac].icon = icon
                    if (!isNaN(bat) && bat >= 0) map[mac].battery = bat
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
        stderr: StdioCollector {
            onStreamFinished: {
                const s = (this.text || "").trim()
                if (s) root.btError = s.replace(/^Error:\s*/, "")
            }
        }
        onExited: (code) => {
            root.btBusyMac = ""
            if (code === 0) root.btError = ""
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
        root.btScanRemainingSec = 8
        Quickshell.execDetached(["sh", "-c", "bluetoothctl --timeout 8 scan on >/dev/null 2>&1"])
        btScanTick.restart()
    }

    Timer {
        id: btScanTick
        interval: 1000
        repeat: true
        onTriggered: {
            root.btScanRemainingSec = Math.max(0, root.btScanRemainingSec - 1)
            if (root.btScanRemainingSec === 0) {
                stop()
                root.btScanning = false
                root.refreshBt()
            }
        }
    }

    function toggleBtDevice(mac, connected) {
        if (!mac || btActProc.running) return
        root.btError = ""
        root.btBusyMac = mac
        btActProc.command = ["sh", root.ctlScript, "bt-toggle", mac, connected ? "connected" : "disconnected"]
        btActProc.running = true
    }

    function forgetBtDevice(mac) {
        if (!mac || btActProc.running) return
        root.btError = ""
        root.btBusyMac = mac
        btActProc.command = ["sh", root.ctlScript, "bt-forget", mac]
        btActProc.running = true
    }

    // ---------- Airplane mode & Night Light ----------
    Process {
        id: miscProc
        command: [
            "sh", "-c",
            Compositor.nightLightCheckCmd +
            "if command -v rfkill >/dev/null 2>&1; then " +
            "  rfkill list 2>/dev/null | awk '/Soft blocked:/{tot++; if($3==\"yes\") blk++} END{if(tot>0 && blk==tot) print \"AIR:1\"; else print \"AIR:0\"}'; " +
            "else echo 'AIR:0'; fi"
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
        if (next) {
            root._prevWifiBeforeAir = root.wifiEnabled
            root._prevBtBeforeAir = root.btEnabled
            root.airplaneMode = true
            Quickshell.execDetached(["sh", "-c", "rfkill block all"])
        } else {
            root.airplaneMode = false
            const cmd = "rfkill unblock all; sleep 0.35; " +
                (root._prevWifiBeforeAir ? "nmcli radio wifi on >/dev/null 2>&1; " : "nmcli radio wifi off >/dev/null 2>&1; ") +
                (root._prevBtBeforeAir ? "bluetoothctl power on >/dev/null 2>&1" : "bluetoothctl power off >/dev/null 2>&1")
            Quickshell.execDetached(["sh", "-c", cmd])
        }
        delayedRefresh.restart()
    }

    function setNightLightTemp(tempK) {
        const t = Math.max(2500, Math.min(6500, Math.round(Number(tempK) || 4200)))
        root.nightLightTemp = t
        if (root.nightLightOn) Compositor.setNightLight(true, t)
    }

    function toggleNightLight() {
        const next = !root.nightLightOn
        root.nightLightOn = next
        Compositor.setNightLight(next, root.nightLightTemp)
        delayedRefresh.restart()
    }

    Timer {
        id: delayedRefresh
        interval: 600
        onTriggered: root.refreshStatus()
    }
}
