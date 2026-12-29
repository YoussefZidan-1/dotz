pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.services

// CPU, memory and uptime, sampled from /proc every 2 seconds.
Singleton {
    id: root

    property real cpu: 0            // 0..1
    property real mem: 0            // 0..1
    property real memUsed: 0        // GiB
    property real memTotal: 0       // GiB
    property real uptime: 0         // seconds
    property real _prevTotal: -1
    property real _prevIdle: -1
    property real _memAvailable: 0

    readonly property string uptimeText: {
        const s = Math.floor(uptime)
        const h = Math.floor(s / 3600)
        const m = Math.floor((s % 3600) / 60)
        return (h > 0 ? h + "H " : "") + (m < 10 ? "0" + m : m) + " MIN"
    }

    readonly property string memText: memTotal > 0 ? memUsed.toFixed(1) + " / " + memTotal.toFixed(0) + " GB" : "--"

    // Single awk invocation directly reading /proc (1 fork instead of 4: sh+head+grep+cut!)
    readonly property var sampleCmd: [
        "awk",
        "FILENAME==\"/proc/stat\" && /^cpu / {print; nextfile} " +
        "FILENAME==\"/proc/meminfo\" && /^(MemTotal|MemAvailable):/ {print} " +
        "FILENAME==\"/proc/uptime\" {print $1; exit}",
        "/proc/stat", "/proc/meminfo", "/proc/uptime"
    ]

    function parse(output) {
        const lines = output.split("\n").map(l => l.trim()).filter(l => l.length > 0)
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i]
            if (line.startsWith("cpu ")) {
                const parts = line.split(/\s+/).slice(1).map(Number)
                const idle = (parts[3] || 0) + (parts[4] || 0)
                let total = 0
                for (let p = 0; p < parts.length; p++) total += parts[p]
                if (root._prevTotal >= 0 && total > root._prevTotal) {
                    const dTotal = total - root._prevTotal
                    const dIdle = idle - root._prevIdle
                    const usage = Math.max(0, Math.min(1, 1 - dIdle / dTotal))
                    root.cpu = root.cpu * 0.4 + usage * 0.6
                }
                root._prevTotal = total
                root._prevIdle = idle
            } else if (line.startsWith("MemTotal:")) {
                root.memTotal = parseFloat(line.split(/\s+/)[1]) / 1048576
            } else if (line.startsWith("MemAvailable:")) {
                root._memAvailable = parseFloat(line.split(/\s+/)[1]) / 1048576
            } else if (line.indexOf(".") >= 0) {
                const up = parseFloat(line)
                if (!isNaN(up)) root.uptime = up
            }
        }
        root.memUsed = Math.max(0, root.memTotal - root._memAvailable)
        root.mem = root.memTotal > 0 ? Math.max(0, Math.min(1, root.memUsed / root.memTotal)) : 0
    }

    property int consumers: 0
    readonly property bool _needSampling: !ShellState.locked && !(Compositor.focusedFullscreen && !ShellState.panel)
        && (root.consumers > 0 || ShellState.panel === "dashboard" || ShellState.settingsOpen || TaskMgr.open || !!PluginManager.getSetting(PluginManager.activeUiId, "showMeters", true))

    // Zero-fork /proc reads via FileView (fallback to awk only if /proc returns empty on Qt)
    FileView { id: statFile; path: "/proc/stat"; blockLoading: true; printErrors: false; watchChanges: false }
    FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true; printErrors: false; watchChanges: false }
    FileView { id: upFile; path: "/proc/uptime"; blockLoading: true; printErrors: false; watchChanges: false }

    function sampleFromProc() {
        statFile.reload()
        memFile.reload()
        upFile.reload()
        const s = String(statFile.text() || "")
        const m = String(memFile.text() || "")
        const u = String(upFile.text() || "")
        if (s.length === 0 || m.length === 0) {
            if (!sampler.running) sampler.running = true
            return
        }
        const firstLine = s.split("\n")[0] || ""
        let out = firstLine + "\n"
        const mLines = m.split("\n")
        for (let i = 0; i < mLines.length; i++) {
            const ln = mLines[i]
            if (ln.startsWith("MemTotal:") || ln.startsWith("MemAvailable:")) out += ln + "\n"
        }
        const upTok = u.trim().split(/\s+/)[0] || ""
        if (upTok) out += upTok + "\n"
        root.parse(out)
    }

    Process {
        id: sampler
        command: root.sampleCmd
        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }

    Timer {
        interval: Config.statsIntervalMs
        running: root._needSampling
        repeat: true
        triggeredOnStart: true
        onTriggered: root.sampleFromProc()
    }
}
