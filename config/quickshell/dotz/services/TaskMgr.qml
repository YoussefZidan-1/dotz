pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Real-time Linux Task Manager backend service.
// Zero CPU while closed! Runs scripts/taskmgr-probe.py only when TaskMgr.open is true.
// Settings persist to ~/.local/share/dotz/taskmgr.json.
Singleton {
    id: root

    property bool open: false
    property string currentPage: "processes"
    property string perfView: "cpu"       // "cpu", "memory", "disk", "network"

    // Persisted Windows Task Manager Settings
    property string updateSpeed: "normal" // "high" (500ms), "normal" (1000ms), "low" (2000ms), "paused"
    property string defaultPage: "processes"
    property string memoryUnit: "MB"      // "MB", "GB", "percent"
    property bool showFullAccount: false
    property bool minimizeOnUse: false
    property bool alwaysOnTop: false
    property bool settingsLoaded: false

    readonly property int pollMs: updateSpeed === "high" ? 500 : (updateSpeed === "low" ? 2000 : 1000)
    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string settingsPath: storeDir + "/taskmgr.json"
    readonly property string probeScript: Qt.resolvedUrl("../scripts/taskmgr-probe.py").toString().replace(/^file:\/\//, "")
    readonly property string probeBin: Qt.resolvedUrl("../scripts/taskmgr-probe/taskmgr-probe").toString().replace(/^file:\/\//, "")

    // Live hardware telemetry
    property real cpuPct: 0
    property real cpuGhz: 0
    property int cpuCores: 1
    property string cpuModel: "CPU"
    property real memPct: 0
    property real memUsedMb: 0
    property real memTotalMb: 0
    property real memAvailMb: 0
    property real memCachedMb: 0
    property real swapUsedMb: 0
    property real swapTotalMb: 0
    property real diskReadKbps: 0
    property real diskWriteKbps: 0
    property real diskActivePct: 0
    property real diskPct: 0
    property real diskUsedGb: 0
    property real diskTotalGb: 0
    property real diskFreeGb: 0
    property real netRxKbps: 0
    property real netTxKbps: 0
    property real netScaleKbps: 128
    property string netIface: "net"
    property string uptimeText: "0:00:00:00"
    property int procCount: 0
    property int threadCount: 0

    readonly property string netScaleLabel: netScaleKbps >= 1024
        ? ((netScaleKbps / 1024).toFixed(netScaleKbps >= 10240 ? 0 : 1) + " MB/s")
        : (Math.round(netScaleKbps) + " KB/s")

    // Rolling 60-sample graphs
    property var cpuHist: []
    property var memHist: []
    property var diskHist: []
    property var netHist: []
    property var netRawKbpsHist: []
    property int histTick: 0

    // Previous cumulative counters for accurate Windows-style delta CPU%
    property double prevCpuTotal: -1
    property double prevCpuIdle: -1
    property var prevProcTicks: ({})
    property double _lastAuxSortMs: 0
    property double prevDiskR: -1
    property double prevDiskW: -1
    property double prevDiskIoMs: -1
    property double prevNetRx: -1
    property double prevNetTx: -1
    property double prevTimeMs: -1
    property bool needsBaselineKick: true

    // Live lists
    property var processes: []
    property var users: []
    property var startupApps: []
    property var services: []
    property var appHistory: ({})    // name -> { name, peakCpu, peakMemMb, samples }
    property var appHistoryList: []
    property bool wantExtras: true
    property int extrasCounter: 0

    FileView {
        id: settingsFile
        path: root.settingsPath
        blockLoading: true
        printErrors: false
        onLoaded: root.loadSettings()
        onLoadFailed: {
            root.settingsLoaded = true
            Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        }
    }

    function loadSettings() {
        if (root.settingsLoaded) return
        root.settingsLoaded = true
        const raw = settingsFile.text()
        if (!raw || raw.trim().length === 0) return
        try {
            const d = JSON.parse(raw)
            if (d.updateSpeed) root.updateSpeed = String(d.updateSpeed)
            if (d.defaultPage) root.defaultPage = String(d.defaultPage)
            if (d.memoryUnit) root.memoryUnit = String(d.memoryUnit)
            if (typeof d.showFullAccount === "boolean") root.showFullAccount = d.showFullAccount
            if (typeof d.minimizeOnUse === "boolean") root.minimizeOnUse = d.minimizeOnUse
            if (typeof d.alwaysOnTop === "boolean") root.alwaysOnTop = d.alwaysOnTop
            root.currentPage = root.defaultPage
        } catch (e) {
            console.warn("dotz: could not parse taskmgr.json:", e)
        }
    }

    function saveSettings() {
        if (!root.settingsLoaded) return
        try {
            settingsFile.setText(JSON.stringify({
                updateSpeed: root.updateSpeed,
                defaultPage: root.defaultPage,
                memoryUnit: root.memoryUnit,
                showFullAccount: root.showFullAccount,
                minimizeOnUse: root.minimizeOnUse,
                alwaysOnTop: root.alwaysOnTop
            }, null, 2))
        } catch (e) {
            console.warn("dotz: failed saving taskmgr.json:", e)
        }
    }

    function _resetHistories() {
        const z = []
        for (let i = 0; i < 60; i++) z.push(0)
        root.cpuHist = z.slice()
        root.memHist = z.slice()
        root.diskHist = z.slice()
        root.netHist = z.slice()
        root.netRawKbpsHist = z.slice()
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        if (!root.settingsLoaded) root.loadSettings()
        root._resetHistories()
    }

    function pushHist(arr, val) {
        const next = arr.slice(1)
        next.push(Math.max(0, Math.min(100, val)))
        return next
    }

    function formatMem(mb) {
        const v = Number(mb) || 0
        if (root.memoryUnit === "GB") return (v / 1024).toFixed(2) + " GB"
        if (root.memoryUnit === "percent") return (root.memTotalMb > 0 ? ((v / root.memTotalMb) * 100).toFixed(1) : "0.0") + "%"
        return v.toFixed(1) + " MB"
    }

    function formatRate(kbps) {
        const v = Number(kbps) || 0
        if (v >= 1024) return (v / 1024).toFixed(1) + " MB/s"
        return v.toFixed(0) + " KB/s"
    }

    property bool usePyFallback: false

    Process {
        id: watchProc
        property bool _didStart: false
        running: root.open && root.updateSpeed !== "paused"
        command: root.usePyFallback
            ? ["python3", root.probeScript, "--watch", (root.pollMs / 1000.0).toFixed(2)]
            : [root.probeBin, "--watch", (root.pollMs / 1000.0).toFixed(2)]
        onStarted: watchProc._didStart = true
        onRunningChanged: {
            if (running) {
                watchProc._didStart = false
            } else if (!watchProc._didStart && !root.usePyFallback && root.open && root.updateSpeed !== "paused") {
                console.warn("dotz: taskmgr-probe binary failed to start, falling back to Python probe")
                root.usePyFallback = true
            }
        }
        onExited: (code) => {
            if ((code === 127 || !watchProc._didStart) && !root.usePyFallback) {
                console.warn("dotz: taskmgr-probe binary missing, falling back to Python probe")
                root.usePyFallback = true
            }
        }
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => {
                const raw = (line || "").trim()
                if (raw.length === 0) return
                try {
                    root.applySnapshot(JSON.parse(raw))
                } catch (e) {
                    console.warn("dotz: taskmgr stream parse error:", e)
                }
            }
        }
    }

    onPollMsChanged: {
        if (watchProc.running) {
            watchProc.running = false
            watchProc.running = true
        }
    }

    Process {
        id: probeProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (raw.length === 0) return
                try {
                    root.applySnapshot(JSON.parse(raw))
                } catch (e) {
                    console.warn("dotz: taskmgr probe parse error:", e)
                }
            }
        }
    }

    Process {
        id: extrasProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const d = JSON.parse(raw)
                    if (Array.isArray(d.startup)) root.startupApps = d.startup
                    if (Array.isArray(d.services)) root.services = d.services
                } catch (e) {
                    console.warn("dotz: taskmgr extras parse error:", e)
                }
            }
        }
    }

    function pollNow(forceExtras) {
        const needEx = !!forceExtras || root.wantExtras
        if (needEx && !extrasProc.running) {
            root.wantExtras = false
            root.extrasCounter++
            extrasProc.command = ["python3", root.probeScript, "--extras-only"]
            extrasProc.running = true
        }
        if (watchProc.running || probeProc.running) return
        probeProc.command = root.usePyFallback ? ["python3", root.probeScript] : [root.probeBin]
        probeProc.running = true
    }

    function applySnapshot(d) {
        const nowMs = Date.now()
        const dt = root.prevTimeMs > 0 ? Math.max(0.2, (nowMs - root.prevTimeMs) / 1000.0) : 1.0

        // Real CPU utilization delta from /proc/stat
        const ct = Number(d.cpuTotal) || 0
        const ci = Number(d.cpuIdle) || 0
        const dTotal = (root.prevCpuTotal >= 0 && ct > root.prevCpuTotal) ? (ct - root.prevCpuTotal) : 0
        if (dTotal > 0) {
            const dIdle = Math.max(0, ci - root.prevCpuIdle)
            root.cpuPct = Math.max(0, Math.min(100, Math.round(((dTotal - dIdle) / dTotal) * 1000) / 10))
        }
        root.prevCpuTotal = ct
        root.prevCpuIdle = ci

        // Real Disk read/write KB/s + true kernel Active Time % (field 12 io_ticks)
        const dr = Number(d.diskReadBytes) || 0
        const dw = Number(d.diskWriteBytes) || 0
        const dio = Number(d.diskIoMs) || 0
        if (root.prevDiskR >= 0 && dr >= root.prevDiskR && dw >= root.prevDiskW) {
            root.diskReadKbps = (dr - root.prevDiskR) / 1024.0 / dt
            root.diskWriteKbps = (dw - root.prevDiskW) / 1024.0 / dt
        }
        if (root.prevDiskIoMs >= 0 && dio >= root.prevDiskIoMs) {
            const dIo = dio - root.prevDiskIoMs
            const diskCount = Math.max(1, Number(d.diskCount) || 1)
            root.diskActivePct = Math.max(0, Math.min(100, Math.round((dIo / (dt * 1000.0 * diskCount)) * 1000) / 10))
        }
        root.prevDiskR = dr
        root.prevDiskW = dw
        root.prevDiskIoMs = dio

        // Real Network Rx/Tx KB/s delta
        const nrx = Number(d.netRxBytes) || 0
        const ntx = Number(d.netTxBytes) || 0
        if (root.prevNetRx >= 0 && nrx >= root.prevNetRx && ntx >= root.prevNetTx) {
            root.netRxKbps = (nrx - root.prevNetRx) / 1024.0 / dt
            root.netTxKbps = (ntx - root.prevNetTx) / 1024.0 / dt
        }
        root.prevNetRx = nrx
        root.prevNetTx = ntx
        root.prevTimeMs = nowMs

        root.cpuModel = String(d.cpuModel || "CPU")
        root.cpuGhz = Number(d.cpuGhz) || 0
        root.cpuCores = Number(d.cpuCores) || 1
        root.netIface = String(d.netIface || "net")
        root.uptimeText = String(d.uptime || "0:00:00:00")
        root.procCount = Number(d.procCount) || 0
        root.threadCount = Number(d.threads) || 0

        if (d.mem) {
            root.memPct = Number(d.mem.pct) || 0
            root.memUsedMb = Number(d.mem.usedMb) || 0
            root.memTotalMb = Number(d.mem.totalMb) || 0
            root.memAvailMb = Number(d.mem.availMb) || 0
            root.memCachedMb = Number(d.mem.cachedMb) || 0
            root.swapUsedMb = Number(d.mem.swapUsedMb) || 0
            root.swapTotalMb = Number(d.mem.swapTotalMb) || 0
        }
        if (d.diskUsage) {
            root.diskPct = Number(d.diskUsage.pct) || 0
            root.diskUsedGb = Number(d.diskUsage.usedGb) || 0
            root.diskTotalGb = Number(d.diskUsage.totalGb) || 0
            root.diskFreeGb = Number(d.diskUsage.freeGb) || 0
        }

        const rawProcs = Array.isArray(d.processes) ? d.processes : []
        const nextTicks = ({})
        const procs = []
        const usersMap = ({})

        // Compute true normalized delta CPU% per PID (sum across all PIDs == total CPU%!)
        for (let i = 0; i < rawProcs.length; i++) {
            const rp = rawProcs[i]
            const pidKey = String(rp.pid)
            const curT = Number(rp.ticks) || 0
            nextTicks[pidKey] = curT
            let cpu = 0
            if (dTotal > 0 && root.prevProcTicks[pidKey] !== undefined) {
                const dProc = curT - root.prevProcTicks[pidKey]
                if (dProc > 0) {
                    cpu = Math.min(100, Math.round((dProc / dTotal) * 1000) / 10)
                }
            }
            const p = {
                pid: rp.pid,
                ppid: rp.ppid,
                name: rp.name,
                user: rp.user,
                status: rp.status,
                cpu: cpu,
                memMb: rp.memMb,
                threads: rp.threads,
                cmd: rp.cmd
            }
            procs.push(p)
            const u = usersMap[p.user] || { user: p.user, procs: 0, cpu: 0, memMb: 0 }
            u.procs++
            u.cpu += cpu
            u.memMb += p.memMb
            usersMap[p.user] = u
        }
        root.prevProcTicks = nextTicks
        root.processes = procs

        const rebuildAux = (root._lastAuxSortMs === 0) || (nowMs - root._lastAuxSortMs >= 5000)
        if (rebuildAux) {
            root._lastAuxSortMs = nowMs
            const uList = Object.keys(usersMap).map(k => ({
                user: usersMap[k].user,
                procs: usersMap[k].procs,
                cpu: Math.round(usersMap[k].cpu * 10) / 10,
                memMb: Math.round(usersMap[k].memMb * 10) / 10
            }))
            uList.sort((a, b) => b.memMb - a.memMb)
            root.users = uList
        }
        if (Array.isArray(d.startup)) root.startupApps = d.startup
        if (Array.isArray(d.services)) root.services = d.services

        // Track session app history (accumulate every tick; sort/slice every 5s)
        const hist = root.appHistory
        for (let i = 0; i < procs.length; i++) {
            const p = procs[i]
            if (p.cpu < 0.1 && p.memMb < 10) continue
            const k = p.name
            const cur = hist[k] || { name: k, peakCpu: 0, peakMemMb: 0, cpuSum: 0, samples: 0 }
            cur.peakCpu = Math.max(cur.peakCpu, p.cpu)
            cur.peakMemMb = Math.max(cur.peakMemMb, p.memMb)
            cur.cpuSum += p.cpu * dt
            cur.samples++
            hist[k] = cur
        }
        if (rebuildAux) {
            const hlist = Object.keys(hist).map(k => hist[k])
            hlist.sort((a, b) => b.cpuSum - a.cpuSum)
            if (hlist.length > 150) {
                const pruned = ({})
                for (let i = 0; i < 150; i++) pruned[hlist[i].name] = hlist[i]
                root.appHistory = pruned
            }
            root.appHistoryList = hlist.slice(0, 60)
        }

        // Push REAL graph samples:
        // - CPU & Memory & Disk Active: exact 0..100% kernel utilization
        // - Network: real auto-scaled throughput (0..peak) just like Windows Task Manager
        if (dTotal > 0) {
            root.cpuHist = root.pushHist(root.cpuHist, root.cpuPct)
            root.memHist = root.pushHist(root.memHist, root.memPct)
            root.diskHist = root.pushHist(root.diskHist, root.diskActivePct)

            const netNow = root.netRxKbps + root.netTxKbps
            const rawNext = root.netRawKbpsHist.slice(1)
            rawNext.push(Math.max(0, netNow))
            root.netRawKbpsHist = rawNext
            let peak = 64
            for (let m = 0; m < rawNext.length; m++) if (rawNext[m] > peak) peak = rawNext[m]
            // Snap ceiling cleanly up to a nice human scale (100 KB/s, 500 KB/s, 1 MB/s, 10 MB/s...)
            let nice = 128
            if (peak > 10240) nice = Math.ceil(peak / 10240) * 10240
            else if (peak > 1024) nice = Math.ceil(peak / 1024) * 1024
            else if (peak > 256) nice = Math.ceil(peak / 256) * 256
            root.netScaleKbps = nice
            root.netHist = rawNext.map(v => Math.max(0, Math.min(100, (v / nice) * 100)))
            root.histTick++
        } else {
            root.needsBaselineKick = false
        }
    }

    onOpenChanged: {
        if (!root.open) {
            root.processes = []
            root.users = []
            root.startupApps = []
            root.services = []
            root.prevProcTicks = Object.create(null)
            root.cpuHist = []
            root.memHist = []
            root.diskHist = []
            root.netHist = []
            root.netRawKbpsHist = []
        }
    }

    function openWindow(page) {
        if (page) root.currentPage = page
        else root.currentPage = root.defaultPage
        // Reset previous delta counters on reopen so first tick doesn't span the entire closed duration.
        root.prevCpuTotal = -1
        root.prevCpuIdle = -1
        root.prevProcTicks = ({})
        root.prevDiskR = -1
        root.prevDiskW = -1
        root.prevDiskIoMs = -1
        root.prevNetRx = -1
        root.prevNetTx = -1
        root.prevTimeMs = -1
        root.wantExtras = true
        root.needsBaselineKick = true
        root._resetHistories()
        root.open = true
        root.pollNow(true)
    }

    function toggleWindow() {
        if (root.open) {
            root.open = false
        } else {
            root.openWindow(root.defaultPage)
        }
    }

    Process {
        id: killProc
        property string label: ""
        property bool force: false
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: (code) => {
            if (code === 0) {
                Notifs.notifySystem("TASK MANAGER", killProc.force ? "TASK TERMINATED" : "END TASK SENT", killProc.label, 1)
            } else {
                const err = (stderr.text || "").trim().split("\n")[0] || ("exit code " + code)
                Notifs.notifySystem("TASK MANAGER", "END TASK FAILED", killProc.label + ": " + err, 2)
            }
            pollLater.restart()
        }
    }

    function endTask(pid, force) {
        const sig = force ? "-9" : "-15"
        if (killProc.running) {
            Quickshell.execDetached(["kill", sig, String(pid)])
            pollLater.restart()
            return
        }
        killProc.force = !!force
        killProc.label = "PID " + pid + " (" + sig + ")"
        killProc.command = ["kill", sig, String(pid)]
        killProc.running = true
    }

    function endTasks(pids, force, label) {
        const list = (Array.isArray(pids) ? pids : [pids]).map(x => String(Number(x) || 0)).filter(x => x !== "0")
        if (list.length === 0) return
        if (list.length === 1) { root.endTask(list[0], force); return }
        const sig = force ? "-9" : "-15"
        if (killProc.running) {
            Quickshell.execDetached(["kill", sig].concat(list))
            pollLater.restart()
            return
        }
        killProc.force = !!force
        killProc.label = (label || "App") + " (" + list.length + " processes)"
        killProc.command = ["kill", sig].concat(list)
        killProc.running = true
    }

    readonly property string launchScript: Qt.resolvedUrl("../scripts/launch-app.sh").toString().replace(/^file:\/\//, "")

    function runTask(cmdLine) {
        const c = String(cmdLine || "").trim()
        if (c.length === 0) return
        Quickshell.execDetached([root.launchScript, "--hint", "taskmgr", "--", "sh", "-c", c])
        Notifs.notifySystem("TASK MANAGER", "NEW TASK STARTED", c, 1)
        pollLater.restart()
    }

    Process {
        id: svcProc
        property string unit: ""
        property string action: ""
        stderr: StdioCollector {}
        onExited: (code) => {
            if (code !== 0) {
                const msg = (code === 126 || code === 127)
                    ? "Authorization canceled or pkexec missing."
                    : ((stderr.text || "").trim().split("\n")[0] || ("exit code " + code))
                Notifs.notifySystem("SERVICES", svcProc.action.toUpperCase() + " FAILED", svcProc.unit + ": " + msg, 2)
            }
            pollLater.restart()
        }
    }

    function serviceAction(unit, action, scope) {
        if (!unit || !action || svcProc.running) return
        const isUser = String(scope || "system") === "user"
        svcProc.unit = String(unit)
        svcProc.action = String(action)
        svcProc.command = isUser
            ? ["systemctl", "--user", String(action), String(unit)]
            : ["pkexec", "systemctl", String(action), String(unit)]
        svcProc.running = true
    }

    // Standard XDG autostart enable/disable (zero sudo needed — writes Hidden=true/false
    // in ~/.config/autostart/<file>.desktop, copying from /etc/xdg/autostart if needed!)
    function setStartupEnabled(item, enabled) {
        if (!item || !item.file) return
        const script = Qt.resolvedUrl("../scripts/toggle-autostart.py").toString().replace(/^file:\/\//, "")
        Quickshell.execDetached(["python3", script, String(item.file), String(item.path || ""), enabled ? "1" : "0"])
        Notifs.notifySystem("STARTUP", enabled ? "ENABLED" : "DISABLED", String(item.name || item.file), 1)
        pollLater.restart()
    }

    Timer {
        id: pollLater
        interval: 450
        onTriggered: if (root.open) root.pollNow(true)
    }

    // ---- Shared app-grouping & icon resolution (used by any UI skin's Task Manager!) ----
    // System, session, compositor & generic runtime processes that must NEVER
    // act as a parent group (prevents hiding the whole desktop under sddm/systemd/Hyprland!).
    readonly property var groupDenylist: ({
        "sddm": 1, "sddm-helper": 1, "systemd": 1, "init": 1, "kthreadd": 1,
        "hyprland": 1, "start-hyprland": 1, "hyprpaper": 1, "hypridle": 1, "hyprlock": 1,
        "xdg-desktop-portal": 1, "xdg-desktop-portal-hyprland": 1, "xdg-desktop-portal-gtk": 1,
        "xdg-document-portal": 1, "xdg-permission-store": 1,
        "dbus-daemon": 1, "dbus-broker": 1, "dbus-broker-launch": 1,
        "pipewire": 1, "pipewire-pulse": 1, "wireplumber": 1,
        "bash": 1, "zsh": 1, "fish": 1, "sh": 1, "dash": 1, "csh": 1, "tcsh": 1,
        "qs": 1, "quickshell": 1, "python": 1, "python3": 1, "node": 1, "perl": 1, "ruby": 1,
        "sudo": 1, "su": 1, "login": 1, "polkitd": 1, "upowerd": 1,
        "networkmanager": 1, "wpa_supplicant": 1, "bluetoothd": 1, "udevd": 1, "systemd-udevd": 1,
        "journald": 1, "systemd-journald": 1, "systemd-logind": 1, "awk": 1, "grep": 1, "cat": 1, "sleep": 1
    })

    // Lookup map from normalized name / desktop id / executable -> { key, name, icon, iconUrl }
    readonly property var appMetaMap: {
        const map = ({})
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : []
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            if (!a) continue
            const idClean = String(a.id || "").toLowerCase().replace(/\.desktop$/, "")
            const displayName = String(a.name || idClean || "")
            const icon = String(a.icon || "")
            const iconUrl = icon ? Quickshell.iconPath(icon, "") : ""
            const meta = { key: "app:" + (idClean || displayName.toLowerCase()), name: displayName, icon: icon, iconUrl: iconUrl }
            const keys = []
            if (displayName) keys.push(displayName.toLowerCase())
            if (idClean) {
                keys.push(idClean)
                const tail = idClean.split(".").pop()
                if (tail && tail.length > 2) keys.push(tail)
            }
            if (a.command && a.command.length > 0) {
                const bin = String(a.command[0]).split("/").pop().toLowerCase()
                if (bin) {
                    keys.push(bin)
                    const stripped = bin.replace(/-(bin|esr|wrapper|gui|app|electron)$/i, "")
                    if (stripped && stripped.length > 1) keys.push(stripped)
                }
            }
            for (let k = 0; k < keys.length; k++) {
                const kk = keys[k]
                if (kk && !root.groupDenylist[kk] && !map[kk]) map[kk] = meta
            }
        }
        return map
    }

    property var _procMetaCache: ({})
    onAppMetaMapChanged: _procMetaCache = ({})

    function matchAppMeta(procName, cmdLine) {
        const n = String(procName || "").toLowerCase()
        if (root.groupDenylist[n]) return null
        const cKey = n + "|" + String(cmdLine || "")
        if (root._procMetaCache[cKey] !== undefined) return root._procMetaCache[cKey]
        const m = root.appMetaMap
        let res = null
        if (n && m[n]) res = m[n]
        if (!res) {
            const base = n.replace(/-(bin|esr|wrapper|gui|app|electron)$/i, "")
            if (base && !root.groupDenylist[base] && m[base]) res = m[base]
        }
        if (!res && cmdLine) {
            const first = String(cmdLine).split(/\s+/)[0].split("/").pop().toLowerCase()
            if (first && !root.groupDenylist[first]) {
                if (m[first]) res = m[first]
                else {
                    const fb = first.replace(/-(bin|esr|wrapper|gui|app|electron)$/i, "")
                    if (fb && !root.groupDenylist[fb] && m[fb]) res = m[fb]
                }
            }
        }
        if (Object.keys(root._procMetaCache).length >= 256) {
            const cache = root._procMetaCache
            for (const ck in cache) delete cache[ck]
        }
        root._procMetaCache[cKey] = res
        return res
    }

    function resolveProcIcon(procName, cmdLine) {
        const meta = root.matchAppMeta(procName, cmdLine)
        return (meta && meta.iconUrl) ? meta.iconUrl : ""
    }

    // Smart user-app grouping (Windows 11 style):
    // ONLY groups processes belonging to real user desktop apps (e.g. Zen Browser
    // + all its Web Content/RDD/Socket helper processes -> ONE expandable row!).
    function buildDisplayProcRows(searchQuery, sortKey, sortDesc, expandedGroups) {
        const q = String(searchQuery || "").trim().toLowerCase()
        const src = root.processes
        const expMap = expandedGroups || ({})
        const byPid = ({})
        const rootAppByPid = ({})
        for (let i = 0; i < src.length; i++) {
            const p = src[i]
            byPid[p.pid] = p
            if (p.user !== "root") {
                const meta = root.matchAppMeta(p.name, p.cmd)
                if (meta) rootAppByPid[p.pid] = meta
            }
        }

        function resolveGroup(p) {
            if (p.user === "root") return null
            const own = rootAppByPid[p.pid]
            if (own) return own
            let cur = p
            const seen = ({})
            for (let depth = 0; depth < 12; depth++) {
                const pp = cur.ppid
                if (!pp || pp <= 1 || seen[pp]) break
                seen[pp] = true
                const parent = byPid[pp]
                if (!parent || parent.user !== p.user) break
                const pn = String(parent.name || "").toLowerCase()
                if (root.groupDenylist[pn]) break
                if (rootAppByPid[pp]) return rootAppByPid[pp]
                cur = parent
            }
            return null
        }

        const groups = ({})
        const singles = []
        for (let i = 0; i < src.length; i++) {
            const p = src[i]
            const meta = resolveGroup(p)
            if (!meta) {
                singles.push(p)
                continue
            }
            let g = groups[meta.key]
            if (!g) {
                g = {
                    key: meta.key, name: meta.name, icon: meta.icon, iconUrl: meta.iconUrl || "",
                    user: p.user, status: p.status, cpu: 0, memMb: 0, mainPid: p.pid,
                    mainScore: (rootAppByPid[p.pid] ? 1000000 : 0) + (Number(p.memMb) || 0),
                    children: []
                }
                groups[meta.key] = g
            }
            g.cpu += Number(p.cpu) || 0
            g.memMb += Number(p.memMb) || 0
            if (p.status === "Running") g.status = "Running"
            const sc = (rootAppByPid[p.pid] ? 1000000 : 0) + (Number(p.memMb) || 0)
            if (sc > g.mainScore) {
                g.mainScore = sc
                g.mainPid = p.pid
            }
            g.children.push(p)
        }

        const entries = []
        const gKeys = Object.keys(groups)
        for (let i = 0; i < gKeys.length; i++) {
            const g = groups[gKeys[i]]
            if (g.children.length === 1) {
                const only = g.children[0]
                if (q.length > 0) {
                    const hay = (g.name + " " + only.name + " " + only.user + " " + only.pid + " " + only.cmd).toLowerCase()
                    if (hay.indexOf(q) < 0) continue
                }
                entries.push({
                    isGroup: false, isChild: false, groupKey: "", childCount: 1, expanded: false,
                    pid: only.pid, pidsCsv: String(only.pid), name: g.name || only.name, iconUrl: g.iconUrl,
                    user: only.user, status: only.status, cpu: Number(only.cpu) || 0, memMb: Number(only.memMb) || 0,
                    cmd: String(only.cmd || "")
                })
                continue
            }
            if (q.length > 0) {
                let hit = (g.name + " " + g.user + " " + g.mainPid).toLowerCase().indexOf(q) >= 0
                if (!hit) {
                    for (let c = 0; c < g.children.length; c++) {
                        const cp = g.children[c]
                        if ((cp.name + " " + cp.pid + " " + cp.cmd).toLowerCase().indexOf(q) >= 0) { hit = true; break }
                    }
                }
                if (!hit) continue
            }
            const pidsCsv = g.children.map(cp => cp.pid).join(",")
            const isExp = !!expMap[g.key] || (q.length > 0)
            entries.push({
                isGroup: true, isChild: false, groupKey: g.key, childCount: g.children.length, expanded: isExp,
                pid: g.mainPid, pidsCsv: pidsCsv, name: g.name, iconUrl: g.iconUrl,
                user: g.user, status: g.status,
                cpu: Math.round(g.cpu * 10) / 10, memMb: Math.round(g.memMb * 10) / 10,
                cmd: g.children[0] ? String(g.children[0].cmd || "") : "", _children: g.children
            })
        }

        for (let i = 0; i < singles.length; i++) {
            const p = singles[i]
            if (q.length > 0) {
                const hay = (p.name + " " + p.user + " " + p.pid + " " + p.cmd).toLowerCase()
                if (hay.indexOf(q) < 0) continue
            }
            entries.push({
                isGroup: false, isChild: false, groupKey: "", childCount: 1, expanded: false,
                pid: p.pid, pidsCsv: String(p.pid), name: String(p.name || ""),
                iconUrl: root.resolveProcIcon(p.name, p.cmd),
                user: String(p.user || ""), status: String(p.status || ""),
                cpu: Number(p.cpu) || 0, memMb: Number(p.memMb) || 0, cmd: String(p.cmd || "")
            })
        }

        const k = sortKey || "cpu"
        const dir = sortDesc ? -1 : 1
        const cmp = (a, b) => {
            if (k === "name" || k === "status" || k === "user") {
                return String(a[k] || "").localeCompare(String(b[k] || "")) * dir
            }
            return ((Number(a[k]) || 0) - (Number(b[k]) || 0)) * dir
        }
        entries.sort(cmp)

        const flat = []
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i]
            const ch = e._children
            delete e._children
            flat.push(e)
            if (e.isGroup && e.expanded && ch) {
                const sortedCh = ch.slice().sort(cmp)
                for (let c = 0; c < sortedCh.length; c++) {
                    const cp = sortedCh[c]
                    flat.push({
                        isGroup: false, isChild: true, groupKey: e.groupKey, childCount: 1, expanded: false,
                        pid: cp.pid, pidsCsv: String(cp.pid), name: String(cp.name || ""),
                        iconUrl: e.iconUrl, user: String(cp.user || ""), status: String(cp.status || ""),
                        cpu: Number(cp.cpu) || 0, memMb: Number(cp.memMb) || 0, cmd: String(cp.cmd || "")
                    })
                }
            }
        }
        return flat
    }
}
