pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// Tiny zero-idle-CPU Power, Keep-Awake (Caffeine), Power Profiles & Battery Health service.
// Polls /sys/class/power_supply/BAT* and `powerprofilesctl` strictly while ControlCenter is open.
Singleton {
    id: root

    property bool activePanel: false

    // ---- Battery & UPower ----
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isPresent && battery.percentage >= 0
    readonly property int percentage: hasBattery ? Math.round(battery.percentage * 100) : -1
    readonly property bool charging: hasBattery && (battery.state === 1 || battery.state === 5)
    readonly property string statusText: {
        if (!hasBattery) return "AC Power"
        if (battery.state === 4) return "Fully Charged"
        if (battery.state === 1) return "Charging"
        if (battery.state === 5) return "Pending Charge"
        return "Discharging"
    }
    readonly property string timeRemainingText: {
        if (!hasBattery || !battery) return ""
        const sec = root.charging ? Number(battery.timeToFull || 0) : Number(battery.timeToEmpty || 0)
        if (!isFinite(sec) || sec <= 60) return ""
        const h = Math.floor(sec / 3600)
        const m = Math.floor((sec % 3600) / 60)
        return h > 0 ? (h + "h " + m + "m") : (m + "m")
    }

    property real powerWatts: 0
    property int healthPct: -1
    property int cycleCount: -1

    // ---- Power Profiles (powerprofilesctl) ----
    property bool profilesAvailable: false
    property string activeProfile: "balanced"
    property var availableProfiles: []

    function setProfile(p) {
        const target = String(p || "")
        if (!target || !root.profilesAvailable || profileSetProc.running) return
        root.activeProfile = target
        profileSetProc.command = ["powerprofilesctl", "set", target]
        profileSetProc.running = true
    }

    function cycleProfile() {
        if (!root.profilesAvailable || root.availableProfiles.length === 0) return
        const idx = root.availableProfiles.indexOf(root.activeProfile)
        const next = root.availableProfiles[(idx + 1) % root.availableProfiles.length]
        root.setProfile(next)
    }

    function profileLabel(p) {
        const s = String(p || root.activeProfile || "balanced")
        if (s === "power-saver") return "Saver"
        if (s === "performance") return "Perf"
        return "Balanced"
    }

    // ---- Keep Awake (Caffeine via systemd-inhibit) ----
    // caffeineMode: 0 = off, -1 = indefinite, >0 = minutes remaining timer
    property int caffeineMode: 0
    property int caffeineRemainingSec: 0
    readonly property bool caffeineActive: root.caffeineMode !== 0
    readonly property string caffeineRemainingText: {
        if (root.caffeineMode === 0) return "Off"
        if (root.caffeineMode < 0) return "Always"
        const s = Math.max(0, root.caffeineRemainingSec)
        const m = Math.floor(s / 60)
        const rem = s % 60
        return m > 0 ? (m + "m " + (rem < 10 ? "0" : "") + rem + "s") : (rem + "s")
    }

    function setCaffeineMinutes(mins) {
        const m = Math.round(Number(mins) || 0)
        if (inhibitProc.running) inhibitProc.running = false
        caffeineTimer.stop()
        if (m === 0) {
            root.caffeineMode = 0
            root.caffeineRemainingSec = 0
            return
        }
        if (m < 0) {
            root.caffeineMode = -1
            root.caffeineRemainingSec = 0
            inhibitProc.command = ["systemd-inhibit", "--what=idle:sleep", "--who=dotz", "--why=Keep Awake", "sleep", "infinity"]
            inhibitProc.running = true
            return
        }
        root.caffeineMode = m
        root.caffeineRemainingSec = m * 60
        inhibitProc.command = ["systemd-inhibit", "--what=idle:sleep", "--who=dotz", "--why=Keep Awake", "sleep", String(m * 60)]
        inhibitProc.running = true
        caffeineTimer.restart()
    }

    function toggleCaffeine() {
        root.setCaffeineMinutes(root.caffeineActive ? 0 : -1)
    }

    Process {
        id: inhibitProc
        onExited: {
            if (root.caffeineMode !== 0) {
                root.caffeineMode = 0
                root.caffeineRemainingSec = 0
                caffeineTimer.stop()
            }
        }
    }

    Timer {
        id: caffeineTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.caffeineMode <= 0) { stop(); return }
            root.caffeineRemainingSec = Math.max(0, root.caffeineRemainingSec - 1)
            if (root.caffeineRemainingSec === 0) root.setCaffeineMinutes(0)
        }
    }

    // ---- On-demand refresh while Control Center is open ----
    function refresh() {
        if (!batProc.running) batProc.running = true
        if (!profileProc.running) profileProc.running = true
    }

    onActivePanelChanged: if (activePanel) root.refresh()

    Timer {
        interval: 6000
        repeat: true
        running: root.activePanel
        triggeredOnStart: false
        onTriggered: root.refresh()
    }

    Process {
        id: batProc
        command: [
            "sh", "-c",
            "for b in /sys/class/power_supply/BAT*; do " +
            "  [ -d \"$b\" ] || continue; " +
            "  for k in power_now current_now voltage_now energy_full energy_full_design charge_full charge_full_design cycle_count; do " +
            "    [ -r \"$b/$k\" ] && printf '%s:%s\\n' \"$k\" \"$(cat \"$b/$k\")\"; " +
            "  done; " +
            "  break; " +
            "done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                const kv = {}
                raw.split("\n").forEach(l => {
                    const idx = l.indexOf(":")
                    if (idx > 0) kv[l.slice(0, idx)] = Number(l.slice(idx + 1)) || 0
                })
                if (kv.power_now > 0) {
                    root.powerWatts = Math.round((kv.power_now / 1e6) * 10) / 10
                } else if (kv.current_now > 0 && kv.voltage_now > 0) {
                    root.powerWatts = Math.round(((kv.current_now * kv.voltage_now) / 1e12) * 10) / 10
                } else {
                    root.powerWatts = 0
                }
                const ef = kv.energy_full || kv.charge_full || 0
                const ed = kv.energy_full_design || kv.charge_full_design || 0
                root.healthPct = (ef > 0 && ed > 0) ? Math.min(100, Math.round((ef / ed) * 100)) : -1
                root.cycleCount = kv.cycle_count > 0 ? Math.round(kv.cycle_count) : -1
            }
        }
    }

    Process {
        id: profileProc
        command: [
            "sh", "-c",
            "command -v powerprofilesctl >/dev/null 2>&1 || { echo 'NO_PP'; exit 0; }; " +
            "echo \"CUR:$(powerprofilesctl get 2>/dev/null)\"; " +
            "powerprofilesctl list 2>/dev/null | awk '/^[* ]*[a-z-]+:/{gsub(/[* :]/,\"\",$1); print \"OPT:\"$1}'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw || raw === "NO_PP") { root.profilesAvailable = false; root.availableProfiles = []; return }
                let cur = "balanced"
                const opts = []
                raw.split("\n").forEach(l => {
                    if (l.startsWith("CUR:")) cur = l.slice(4).trim() || cur
                    else if (l.startsWith("OPT:")) {
                        const o = l.slice(4).trim()
                        if (o && opts.indexOf(o) < 0) opts.push(o)
                    }
                })
                root.profilesAvailable = opts.length > 0
                root.availableProfiles = opts
                root.activeProfile = cur
            }
        }
    }

    Process {
        id: profileSetProc
        onExited: if (!profileProc.running) profileProc.running = true
    }

    Component.onDestruction: {
        if (inhibitProc.running) inhibitProc.running = false
    }
}
