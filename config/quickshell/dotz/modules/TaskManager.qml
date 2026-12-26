import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Separated, movable, resizable Windows 11 Task Manager clone in authentic Sonic Mania style!
// - Accurate Windows-style normalized delta CPU% per PID (sum == total CPU%!)
// - Real app icons resolved from DesktopEntries (+ clean Mania PixelIcon fallback)
// - Flat sortable list backed by an in-place ListModel (NEVER resets scroll!)
// - Right-click context menu + inline hover END button + top END TASK dialog
// - Zero collapsed layouts at any size down to 780x520
FloatingWindow {
    id: win

    title: "Task Manager"
    readonly property int availW: Math.max(780, (Quickshell.screens[0] ? Quickshell.screens[0].width : 1280) - 32)
    readonly property int availH: Math.max(460, (Quickshell.screens[0] ? Quickshell.screens[0].height : 720) - Config.barReserveHeight - 24)
    property bool _sizeArmed: false
    implicitWidth: Math.max(780, Math.min(availW, Math.round(Number(Config.get("taskmgr.windowWidth", 1080)) || 1080)))
    implicitHeight: Math.max(460, Math.min(availH, Math.round(Number(Config.get("taskmgr.windowHeight", 620)) || 620)))
    minimumSize: Qt.size(780, Math.min(520, availH))
    color: Theme.canvas
    visible: TaskMgr.open

    onWidthChanged: if (win.visible && win._sizeArmed && win.width >= 780) sizeSaveTimer.restart()
    onHeightChanged: if (win.visible && win._sizeArmed && win.height >= 460) sizeSaveTimer.restart()

    Timer {
        id: armSizeTimer
        interval: 400
        onTriggered: win._sizeArmed = true
    }

    Timer {
        id: sizeSaveTimer
        interval: 350
        onTriggered: {
            const w = Math.max(780, Math.min(win.availW, Math.round(win.width)))
            const h = Math.max(460, Math.min(win.availH, Math.round(win.height)))
            if (Number(Config.get("taskmgr.windowWidth", 0)) !== w) Config.setValue("taskmgr.windowWidth", w)
            if (Number(Config.get("taskmgr.windowHeight", 0)) !== h) Config.setValue("taskmgr.windowHeight", h)
        }
    }

    // Wire alwaysOnTop / minimizeOnUse preferences
    onVisibleChanged: {
        if (visible) {
            win._sizeArmed = false
            armSizeTimer.restart()
            win.pageToken++
            if (TaskMgr.alwaysOnTop) Compositor.pinWindowByTitle("^Task Manager$")
        } else if (TaskMgr.open) {
            win._sizeArmed = false
            TaskMgr.open = false
        }
    }
    Connections {
        target: TaskMgr
        function onAlwaysOnTopChanged() {
            if (!win.visible) return
            Compositor.pinWindowByTitle("^Task Manager$")
        }
    }

    property bool sidebarExpanded: true
    property string searchQuery: ""
    property string sortKey: "cpu"      // "name", "pid", "status", "cpu", "memMb"
    property bool sortDesc: true
    property int selectedPid: -1
    property bool selectedIsGroup: false
    property string selectedProcName: ""
    property var selectedPids: []
    property string selectedUnit: ""
    property string selectedUnitScope: "system"
    property var selectedStartup: null
    property int pageToken: 0
    // Persistent map of expanded user-app group keys (survives refreshes!)
    property var expandedGroups: ({})
    property int expandVersion: 0
    // Inline modal state ("", "run", "end") & right-click context menu
    property string dialogKind: ""
    property bool ctxOpen: false
    property real ctxX: 0
    property real ctxY: 0
    property int ctxPid: -1
    property var ctxPids: []
    property string ctxName: ""
    property string ctxGroupKey: ""
    property bool ctxIsGroup: false

    // Persistent in-place ListModel so scrolling NEVER jumps back to top on refresh!
    ListModel { id: procModel }

    readonly property var navItems: [
        { id: "processes",   label: "Processes",    icon: "star" },
        { id: "performance", label: "Performance",  icon: "ring" },
        { id: "history",     label: "App history",  icon: "note" },
        { id: "startup",     label: "Startup apps", icon: "power" },
        { id: "users",       label: "Users",        icon: "lock" },
        { id: "details",     label: "Details",      icon: "note" },
        { id: "services",    label: "Services",     icon: "bell" }
    ]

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

    // Lookup map from normalized name / desktop id / executable -> { key, name, icon }
    readonly property var appMetaMap: {
        const map = ({})
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : []
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            if (!a) continue
            const idClean = String(a.id || "").toLowerCase().replace(/\.desktop$/, "")
            const displayName = String(a.name || idClean || "")
            const icon = String(a.icon || "")
            const meta = { key: "app:" + (idClean || displayName.toLowerCase()), name: displayName, icon: icon }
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
                if (kk && !win.groupDenylist[kk] && !map[kk]) map[kk] = meta
            }
        }
        return map
    }

    property var _procMetaCache: ({})
    onAppMetaMapChanged: _procMetaCache = ({})

    function matchAppMeta(procName, cmdLine) {
        const n = String(procName || "").toLowerCase()
        if (win.groupDenylist[n]) return null
        const cKey = n + "|" + String(cmdLine || "")
        if (win._procMetaCache[cKey] !== undefined) return win._procMetaCache[cKey]
        const m = win.appMetaMap
        let res = null
        if (n && m[n]) res = m[n]
        if (!res) {
            const base = n.replace(/-(bin|esr|wrapper|gui|app|electron)$/i, "")
            if (base && !win.groupDenylist[base] && m[base]) res = m[base]
        }
        if (!res && cmdLine) {
            const first = String(cmdLine).split(/\s+/)[0].split("/").pop().toLowerCase()
            if (first && !win.groupDenylist[first]) {
                if (m[first]) res = m[first]
                else {
                    const fb = first.replace(/-(bin|esr|wrapper|gui|app|electron)$/i, "")
                    if (fb && !win.groupDenylist[fb] && m[fb]) res = m[fb]
                }
            }
        }
        const keys = Object.keys(win._procMetaCache)
        if (keys.length >= 256) win._procMetaCache = ({})
        win._procMetaCache[cKey] = res
        return res
    }

    function resolveProcIcon(procName, cmdLine) {
        const meta = win.matchAppMeta(procName, cmdLine)
        return (meta && meta.icon) ? Quickshell.iconPath(meta.icon, "") : ""
    }

    function toggleGroup(key) {
        if (!key) return
        const next = Object.assign({}, win.expandedGroups)
        if (next[key]) delete next[key]
        else next[key] = true
        win.expandedGroups = next
        win.expandVersion++
    }

    function openContextMenu(pid, pids, name, gx, gy, groupKey, isGroup) {
        win.selectedPid = pid
        win.selectedPids = Array.isArray(pids) && pids.length > 0 ? pids : [pid]
        win.selectedProcName = name
        win.ctxPid = pid
        win.ctxPids = win.selectedPids
        win.ctxName = name
        win.ctxGroupKey = groupKey || ""
        win.ctxIsGroup = !!isGroup
        win.ctxX = Math.max(8, Math.min(gx, rootFrame.width - 210))
        win.ctxY = Math.max(8, Math.min(gy, rootFrame.height - 156))
        win.ctxOpen = true
    }

    function switchPage(id) {
        win.ctxOpen = false
        if (TaskMgr.currentPage === id) return
        TaskMgr.currentPage = id
        win.pageToken++
        if (id === "startup" || id === "services") TaskMgr.pollNow(true)
    }

    function toggleSort(key) {
        if (win.sortKey === key) win.sortDesc = !win.sortDesc
        else {
            win.sortKey = key
            win.sortDesc = (key === "cpu" || key === "memMb" || key === "pid")
        }
    }

    function sortArrow(key) {
        if (win.sortKey !== key) return ""
        return win.sortDesc ? " ▼" : " ▲"
    }

    // Flat sorted list (used by Details page)
    readonly property var filteredProcs: {
        const q = win.searchQuery.trim().toLowerCase()
        const src = TaskMgr.processes
        const out = []
        for (let i = 0; i < src.length; i++) {
            const p = src[i]
            if (q.length > 0) {
                const hay = (p.name + " " + p.user + " " + p.pid + " " + p.cmd).toLowerCase()
                if (hay.indexOf(q) < 0) continue
            }
            out.push(p)
        }
        const k = win.sortKey
        const dir = win.sortDesc ? -1 : 1
        out.sort((a, b) => {
            if (k === "name" || k === "status" || k === "user") {
                return String(a[k] || "").localeCompare(String(b[k]) || "") * dir
            }
            return ((Number(a[k]) || 0) - (Number(b[k]) || 0)) * dir
        })
        return out
    }

    // Smart user-app grouping (Windows 11 style):
    // ONLY groups processes belonging to real user desktop apps (e.g. Zen Browser
    // + all its Web Content/RDD/Socket helper processes -> ONE expandable row!).
    // Never nests unrelated apps under sddm, systemd, Hyprland, or shells.
    readonly property var displayProcRows: {
        const _ev = win.expandVersion
        const q = win.searchQuery.trim().toLowerCase()
        const src = TaskMgr.processes
        const byPid = ({})
        const rootAppByPid = ({})
        for (let i = 0; i < src.length; i++) {
            const p = src[i]
            byPid[p.pid] = p
            if (p.user !== "root") {
                const meta = win.matchAppMeta(p.name, p.cmd)
                if (meta) rootAppByPid[p.pid] = meta
            }
        }

        // Resolve nearest non-root matched app ancestor (stopping at denylist/shells/other users)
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
                if (win.groupDenylist[pn]) break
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
                    key: meta.key,
                    name: meta.name,
                    icon: meta.icon,
                    user: p.user,
                    status: p.status,
                    cpu: 0,
                    memMb: 0,
                    mainPid: p.pid,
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

        // Build sortable top-level entries (applying search query cleanly)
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
                    pid: only.pid, pidsCsv: String(only.pid),
                    name: g.name || only.name,
                    iconUrl: g.icon ? Quickshell.iconPath(g.icon, "") : "",
                    user: only.user, status: only.status,
                    cpu: Number(only.cpu) || 0, memMb: Number(only.memMb) || 0,
                    cmd: String(only.cmd || "")
                })
                continue
            }
            // Match either parent app name OR any child process when searching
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
            const isExp = !!win.expandedGroups[g.key] || (q.length > 0)
            entries.push({
                isGroup: true, isChild: false, groupKey: g.key, childCount: g.children.length, expanded: isExp,
                pid: g.mainPid, pidsCsv: pidsCsv,
                name: g.name,
                iconUrl: g.icon ? Quickshell.iconPath(g.icon, "") : "",
                user: g.user, status: g.status,
                cpu: Math.round(g.cpu * 10) / 10,
                memMb: Math.round(g.memMb * 10) / 10,
                cmd: g.children[0] ? String(g.children[0].cmd || "") : "",
                _children: g.children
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
                pid: p.pid, pidsCsv: String(p.pid),
                name: String(p.name || ""),
                iconUrl: win.resolveProcIcon(p.name, p.cmd),
                user: String(p.user || ""), status: String(p.status || ""),
                cpu: Number(p.cpu) || 0, memMb: Number(p.memMb) || 0,
                cmd: String(p.cmd || "")
            })
        }

        const k = win.sortKey
        const dir = win.sortDesc ? -1 : 1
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
                        pid: cp.pid, pidsCsv: String(cp.pid),
                        name: String(cp.name || ""),
                        iconUrl: e.iconUrl,
                        user: String(cp.user || ""), status: String(cp.status || ""),
                        cpu: Number(cp.cpu) || 0, memMb: Number(cp.memMb) || 0,
                        cmd: String(cp.cmd || "")
                    })
                }
            }
        }
        return flat
    }

    function syncProcModel() {
        const list = win.displayProcRows
        const oldCount = procModel.count
        const newCount = list.length
        const common = Math.min(oldCount, newCount)
        for (let i = 0; i < common; i++) {
            const p = list[i]
            const row = procModel.get(i)
            if (row.pid !== p.pid || row.isGroup !== p.isGroup || row.isChild !== p.isChild
                || row.expanded !== p.expanded || row.childCount !== p.childCount
                || row.name !== p.name || row.cpu !== p.cpu || row.memMb !== p.memMb
                || row.status !== p.status || row.pidsCsv !== p.pidsCsv || row.iconUrl !== p.iconUrl) {
                procModel.set(i, p)
            }
        }
        if (newCount > oldCount) {
            for (let i = oldCount; i < newCount; i++) procModel.append(list[i])
        } else if (oldCount > newCount) {
            procModel.remove(newCount, oldCount - newCount)
        }
    }

    onDisplayProcRowsChanged: win.syncProcModel()
    Component.onCompleted: {
        armSizeTimer.restart()
        win.syncProcModel()
    }

    readonly property var filteredServices: {
        const q = win.searchQuery.trim().toLowerCase()
        const src = TaskMgr.services
        if (q.length === 0) return src
        return src.filter(s => (s.name + " " + s.desc + " " + s.status).toLowerCase().indexOf(q) >= 0)
    }

    readonly property var filteredStartup: {
        const q = win.searchQuery.trim().toLowerCase()
        const src = TaskMgr.startupApps
        if (q.length === 0) return src
        return src.filter(a => (a.name + " " + a.cmd + " " + a.source).toLowerCase().indexOf(q) >= 0)
    }

    function formatCpuTime(sec) {
        const s = Math.max(0, Math.round(sec / 100.0))
        const m = Math.floor(s / 60)
        const r = s % 60
        return m + ":" + (r < 10 ? "0" : "") + r
    }

    component PerfGraph: Canvas {
        property var samples: []
        property color strokeColor: Theme.cyan
        property color fillColor: Qt.alpha(Theme.cyan, 0.20)
        property int tick: TaskMgr.histTick
        property bool showGrid: true

        onTickChanged: requestPaint()
        onSamplesChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            const w = width
            const h = height
            ctx.reset()
            if (w <= 4 || h <= 4) return

            ctx.fillStyle = Theme.surfaceDeep
            ctx.fillRect(0, 0, w, h)

            if (showGrid) {
                ctx.strokeStyle = Theme.gridLine
                ctx.lineWidth = 1
                for (let gx = 1; gx < 10; gx++) {
                    const x = Math.round((w * gx) / 10) + 0.5
                    ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke()
                }
                for (let gy = 1; gy < 4; gy++) {
                    const y = Math.round((h * gy) / 4) + 0.5
                    ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke()
                }
            }

            const arr = samples
            if (!arr || arr.length < 2) return
            const step = w / (arr.length - 1)

            ctx.beginPath()
            ctx.moveTo(0, h)
            for (let i = 0; i < arr.length; i++) {
                const v = Math.max(0, Math.min(100, Number(arr[i]) || 0))
                ctx.lineTo(i * step, h - (v / 100) * (h - 4) - 2)
            }
            ctx.lineTo(w, h)
            ctx.closePath()
            ctx.fillStyle = fillColor
            ctx.fill()

            ctx.beginPath()
            for (let i = 0; i < arr.length; i++) {
                const v = Math.max(0, Math.min(100, Number(arr[i]) || 0))
                const px = i * step
                const py = h - (v / 100) * (h - 4) - 2
                if (i === 0) ctx.moveTo(px, py)
                else ctx.lineTo(px, py)
            }
            ctx.strokeStyle = strokeColor
            ctx.lineWidth = 2.5
            ctx.stroke()

            ctx.strokeStyle = Theme.ink
            ctx.lineWidth = 2
            ctx.strokeRect(0, 0, w, h)
        }
    }

    Rectangle {
        id: rootFrame
        anchors.fill: parent
        color: Theme.canvas
        border.color: Theme.ink
        border.width: 4
        focus: true
        Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 220; easing.type: Easing.OutCubic } }

        Keys.onEscapePressed: {
            if (win.ctxOpen) win.ctxOpen = false
            else if (win.dialogKind !== "") win.dialogKind = ""
            else if (searchInput.text.length > 0) searchInput.text = ""
        }

        // ==================== TOP TITLE & COMMAND BAR (zero collision!) ====================
        Rectangle {
            id: topBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 64
            color: Theme.blue
            border.color: Theme.ink
            border.width: 3

            Row {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 5
                Rectangle { width: parent.width * 0.34; height: 5; color: Theme.red }
                Rectangle { width: parent.width * 0.32; height: 5; color: Theme.gold }
                Rectangle { width: parent.width * 0.34; height: 5; color: Theme.green }
            }

            Row {
                id: leftTitleRow
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -2
                spacing: 10

                Slant {
                    width: 36; height: 32; slant: 7
                    fill: hamM.containsMouse ? Theme.gold : Theme.ink
                    borderColor: Theme.ink; borderWidth: 2; shadowVisible: false
                    anchors.verticalCenter: parent.verticalCenter

                    Column {
                        anchors.centerIn: parent; spacing: 3
                        Repeater { model: 3; Rectangle { width: 15; height: 2.5; color: hamM.containsMouse ? Theme.ink : Theme.gold } }
                    }
                    MouseArea {
                        id: hamM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: win.sidebarExpanded = !win.sidebarExpanded
                    }
                }

                CutoutText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: topBar.width >= 900 ? "TASK MANAGER" : "TASKS"
                    color: Theme.gold; bottomColor: Theme.goldDeep
                    outlineColor: Theme.ink; shadowColor: Theme.ink
                    outlineWidth: 2.6; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                    font.family: Theme.titleFamily; font.pixelSize: 24; font.letterSpacing: 1.2
                }
            }

            // Strictly bounded between leftTitleRow and rightBtnsRow so it NEVER collides!
            Slant {
                id: searchWrap
                anchors.left: leftTitleRow.right
                anchors.leftMargin: 16
                anchors.right: rightBtnsRow.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -2
                height: 36
                slant: 8
                fill: Theme.ink
                borderColor: searchInput.activeFocus ? Theme.gold : Theme.blueDeep
                borderWidth: 2
                shadowVisible: false
                padLeft: 12
                padRight: 10

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.uiText; selectionColor: Theme.gold; selectedTextColor: Theme.ink
                    font.family: Theme.uiMonoFamily; font.pixelSize: 12
                    clip: true; selectByMouse: true
                    onTextChanged: win.searchQuery = text
                }
                Text {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    visible: searchInput.text.length === 0 && !searchInput.activeFocus
                    text: "Type a name, publisher, or PID to search"
                    color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                }
            }

            Row {
                id: rightBtnsRow
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -2
                spacing: 8

                ManiaButton {
                    text: topBar.width >= 960 ? "RUN NEW TASK" : "RUN"
                    accent: true; fontSize: 11; barHeight: 26; popRoom: 8; hPadding: 10; slant: 7; shadowSize: 3
                    onClicked: { runInput.text = ""; win.dialogKind = "run"; runFocusTimer.restart() }
                }
                ManiaButton {
                    text: topBar.width >= 960 ? "END TASK" : "END"
                    danger: true; enabled: win.selectedPid > 0; opacity: enabled ? 1.0 : 0.45
                    fontSize: 11; barHeight: 26; popRoom: 8; hPadding: 10; slant: 7; shadowSize: 3
                    onClicked: if (win.selectedPid > 0) win.dialogKind = "end"
                }
                Rectangle {
                    width: 28; height: 28; radius: 14; anchors.verticalCenter: parent.verticalCenter
                    color: closeM.containsMouse ? Theme.gold : Theme.red; border.color: Theme.ink; border.width: 2
                    Text { anchors.centerIn: parent; text: "X"; color: Theme.ink; font.family: Theme.displayFamily; font.pixelSize: 13 }
                    MouseArea { id: closeM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: TaskMgr.open = false }
                }
            }
        }

        // ==================== LEFT NAVIGATION SIDEBAR ====================
        Rectangle {
            id: sidebar
            anchors.left: parent.left; anchors.top: topBar.bottom; anchors.bottom: parent.bottom
            width: win.sidebarExpanded ? 192 : 58
            color: Theme.surfaceNav; border.color: Theme.ink; border.width: 3
            Behavior on width { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

            Column {
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 8; anchors.topMargin: 12; spacing: 6

                Repeater {
                    model: win.navItems
                    Slant {
                        id: navBtn
                        required property var modelData
                        readonly property bool active: TaskMgr.currentPage === modelData.id
                        width: parent.width; height: 38; slant: 8
                        fill: active ? Theme.blue : (navM.containsMouse ? Theme.surfaceHover : "transparent")
                        borderColor: active ? Theme.gold : "transparent"; borderWidth: active ? 2 : 0
                        shadowVisible: active; shadowColor: Theme.crimson; shadowX: 3; shadowY: 3
                        padLeft: 8; padRight: 6

                        Row {
                            anchors.verticalCenter: parent.verticalCenter; spacing: 10
                            PixelIcon { anchors.verticalCenter: parent.verticalCenter; kind: navBtn.modelData.icon; size: 19; color: navBtn.active ? Theme.gold : Theme.white; accentColor: navBtn.active ? Theme.goldDeep : Theme.cyan }
                            Text { visible: win.sidebarExpanded; anchors.verticalCenter: parent.verticalCenter; text: navBtn.modelData.label; color: navBtn.active ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: navBtn.active }
                        }
                        MouseArea { id: navM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.switchPage(navBtn.modelData.id) }
                    }
                }
            }

            Slant {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 8; anchors.bottomMargin: 12; height: 38; slant: 8
                readonly property bool active: TaskMgr.currentPage === "settings"
                fill: active ? Theme.blue : (setM.containsMouse ? Theme.surfaceHover : "transparent")
                borderColor: active ? Theme.gold : "transparent"; borderWidth: active ? 2 : 0
                shadowVisible: active; shadowColor: Theme.crimson; shadowX: 3; shadowY: 3
                padLeft: 8; padRight: 6

                Row {
                    anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    PixelIcon { anchors.verticalCenter: parent.verticalCenter; kind: "ring"; size: 19; color: TaskMgr.currentPage === "settings" ? Theme.gold : Theme.white; accentColor: Theme.goldDeep }
                    Text { visible: win.sidebarExpanded; anchors.verticalCenter: parent.verticalCenter; text: "Settings"; color: TaskMgr.currentPage === "settings" ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: TaskMgr.currentPage === "settings" }
                }
                MouseArea { id: setM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.switchPage("settings") }
            }
        }

        // ==================== MAIN CONTENT STAGE ====================
        Item {
            id: stage
            anchors.left: sidebar.right; anchors.right: parent.right; anchors.top: topBar.bottom; anchors.bottom: parent.bottom
            anchors.margins: 16; clip: true

            // ---------- 1) PROCESSES (Expandable Tree + Real App Icons + Context Menu!) ----------
            ManiaSlideItem {
                anchors.fill: parent
                visible: TaskMgr.currentPage === "processes"
                token: win.pageToken; dir: 1; active: TaskMgr.currentPage === "processes"
                delay: 0; duration: 220; distance: 48

                Column {
                    anchors.fill: parent; spacing: 12

                    // Tall, spacious summary tiles (no crushed text!)
                    Row {
                        width: parent.width; height: 78; spacing: 10
                        readonly property real cw: Math.floor((width - spacing * 3) / 4)

                        Repeater {
                            model: [
                                { lbl: "CPU",     val: TaskMgr.cpuPct.toFixed(1) + "%", sub: TaskMgr.cpuGhz.toFixed(2) + " GHz", col: Theme.cyan,  pv: "cpu" },
                                { lbl: "MEMORY",  val: TaskMgr.memPct.toFixed(0) + "%", sub: (TaskMgr.memUsedMb/1024).toFixed(1) + "/" + (TaskMgr.memTotalMb/1024).toFixed(1) + " GB", col: Theme.gold, pv: "memory" },
                                { lbl: "DISK",    val: TaskMgr.diskActivePct.toFixed(0) + "%", sub: TaskMgr.formatRate(TaskMgr.diskReadKbps + TaskMgr.diskWriteKbps), col: Theme.green, pv: "disk" },
                                { lbl: "NETWORK", val: TaskMgr.formatRate(TaskMgr.netRxKbps + TaskMgr.netTxKbps), sub: TaskMgr.netIface, col: Theme.red, pv: "network" }
                            ]
                            Slant {
                                required property var modelData
                                width: parent.cw; height: 76; slant: 10
                                fill: Theme.ink; borderColor: modelData.col; borderWidth: 2
                                shadowVisible: smM.containsMouse; shadowColor: modelData.col; shadowX: 4; shadowY: 4
                                padLeft: 14; padRight: 10

                                Column {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text { text: modelData.lbl; color: modelData.col; font.family: Theme.logoFamily; font.pixelSize: 12 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.val; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 17; font.bold: true }
                                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.sub; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                                MouseArea {
                                    id: smM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { TaskMgr.perfView = modelData.pv; win.switchPage("performance") }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width; height: parent.height - 90
                        color: Theme.ink; border.color: Theme.ink; border.width: 3

                        Rectangle {
                            id: pHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 34; color: Theme.blue
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                Item {
                                    width: parent.width * 0.42; height: 34
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Name" + win.sortArrow("name"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.toggleSort("name") }
                                }
                                Item {
                                    width: parent.width * 0.14; height: 34
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Status" + win.sortArrow("status"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.toggleSort("status") }
                                }
                                Item {
                                    width: parent.width * 0.13; height: 34
                                    Text { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: "CPU" + win.sortArrow("cpu"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.toggleSort("cpu") }
                                }
                                Item {
                                    width: parent.width * 0.17; height: 34
                                    Text { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: "Memory" + win.sortArrow("memMb"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.toggleSort("memMb") }
                                }
                                Item {
                                    width: parent.width * 0.14; height: 34
                                    Text { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "PID" + win.sortArrow("pid"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.toggleSort("pid") }
                                }
                            }
                        }

                        ManiaScrollBar { flick: procList }
                        ListView {
                            id: procList
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: pHdr.bottom; anchors.bottom: parent.bottom
                            clip: true
                            model: procModel
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: pRow
                                required property int index
                                required property bool isGroup
                                required property bool isChild
                                required property string groupKey
                                required property int childCount
                                required property bool expanded
                                required property int pid
                                required property string pidsCsv
                                required property string name
                                required property string iconUrl
                                required property string user
                                required property string status
                                required property real cpu
                                required property real memMb
                                required property string cmd
                                readonly property bool sel: win.selectedPid === pid && win.selectedIsGroup === pRow.isGroup
                                readonly property bool showEnd: rowHover.hovered || pRow.sel
                                width: procList.width
                                height: pRow.isChild ? 28 : 32
                                color: sel ? Theme.blue : (rowHover.hovered ? Theme.surfaceHover : (pRow.isChild ? Theme.surfaceDeep : (index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt)))

                                // Stable HoverHandler eliminates the MouseArea rightMargin flicker loop!
                                HoverHandler { id: rowHover }

                                Rectangle {
                                    visible: pRow.sel
                                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 4; color: Theme.gold
                                }
                                Rectangle {
                                    visible: pRow.isChild && !pRow.sel
                                    anchors.left: parent.left; anchors.leftMargin: 19; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 2; color: Theme.blue
                                }

                                // Full-row click handler strictly behind chevron & END button (never shrinks!)
                                MouseArea {
                                    id: pM
                                    anchors.fill: parent
                                    z: 0
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (m) => {
                                        win.ctxOpen = false
                                        const pidArr = pRow.pidsCsv ? pRow.pidsCsv.split(",").map(Number) : [pRow.pid]
                                        win.selectedPid = pRow.pid
                                        win.selectedIsGroup = pRow.isGroup
                                        win.selectedPids = pidArr
                                        win.selectedProcName = pRow.isGroup ? (pRow.name + " (" + pRow.childCount + ")") : pRow.name
                                        if (m.button === Qt.RightButton) {
                                            const pt = mapToItem(rootFrame, m.x, m.y)
                                            win.openContextMenu(pRow.pid, pidArr, win.selectedProcName, pt.x, pt.y, pRow.groupKey, pRow.isGroup)
                                        }
                                    }
                                    onDoubleClicked: {
                                        if (pRow.isGroup) win.toggleGroup(pRow.groupKey)
                                    }
                                }

                                Row {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                    z: 1

                                    Row {
                                        width: parent.width * 0.42; height: parent.height; spacing: 6; clip: true

                                        // Expand/collapse chevron strictly for grouped user apps (e.g. Zen Browser)
                                        Item {
                                            visible: pRow.isGroup
                                            width: 18; height: parent.height
                                            Text {
                                                anchors.centerIn: parent
                                                text: pRow.expanded ? "▾" : "▸"
                                                color: chevM.containsMouse ? Theme.gold : Theme.cyan
                                                font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                                            }
                                            MouseArea {
                                                id: chevM
                                                anchors.fill: parent
                                                z: 12
                                                hoverEnabled: true
                                                preventStealing: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.toggleGroup(pRow.groupKey)
                                            }
                                        }

                                        // Clean indentation spacer for expanded child rows
                                        Item {
                                            visible: pRow.isChild
                                            width: 24; height: 1
                                        }

                                        Item {
                                            width: pRow.isChild ? 16 : 20
                                            height: pRow.isChild ? 16 : 20
                                            anchors.verticalCenter: parent.verticalCenter
                                            IconImage {
                                                visible: pRow.iconUrl.length > 0
                                                anchors.fill: parent
                                                source: pRow.iconUrl
                                                implicitSize: pRow.isChild ? 16 : 20
                                            }
                                            PixelIcon {
                                                visible: pRow.iconUrl.length === 0
                                                anchors.centerIn: parent
                                                kind: pRow.user === "root" ? "ring" : "star"
                                                size: pRow.isChild ? 14 : 16
                                                color: pRow.user === "root" ? Theme.cyan : Theme.gold
                                                accentColor: pRow.user === "root" ? Theme.blue : Theme.goldDeep
                                            }
                                        }

                                        Text {
                                            width: Math.max(20, parent.width - (pRow.isGroup ? 54 : (pRow.isChild ? 50 : 30)))
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: pRow.isGroup ? (pRow.name + "  (" + pRow.childCount + ")") : pRow.name
                                            elide: Text.ElideRight
                                            color: pRow.sel ? Theme.gold : (pRow.isChild ? Theme.muted : Theme.white)
                                            font.family: Theme.uiMonoFamily; font.pixelSize: pRow.isChild ? 11 : 12; font.bold: pRow.sel || pRow.isGroup
                                        }
                                    }

                                    Text {
                                        width: parent.width * 0.14; anchors.verticalCenter: parent.verticalCenter
                                        text: pRow.status; elide: Text.ElideRight
                                        color: pRow.status === "Running" ? Theme.green : Theme.muted
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                    }

                                    Rectangle {
                                        width: parent.width * 0.13; height: 28; anchors.verticalCenter: parent.verticalCenter
                                        color: pRow.cpu >= 30 ? Qt.alpha(Theme.red, 0.40) : (pRow.cpu >= 8 ? Qt.alpha(Theme.goldDeep, 0.33) : "transparent")
                                        Text {
                                            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                            text: pRow.cpu.toFixed(1) + "%"
                                            color: pRow.cpu >= 30 ? Theme.gold : Theme.white
                                            font.family: Theme.uiMonoFamily; font.pixelSize: 12
                                        }
                                    }

                                    Rectangle {
                                        width: parent.width * 0.17; height: 28; anchors.verticalCenter: parent.verticalCenter
                                        readonly property real mp: TaskMgr.memTotalMb > 0 ? (pRow.memMb / TaskMgr.memTotalMb) * 100 : 0
                                        color: mp >= 15 ? Qt.alpha(Theme.goldDeep, 0.33) : (mp >= 5 ? Qt.alpha(Theme.canvas, 0.20) : "transparent")
                                        Text {
                                            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                            text: TaskMgr.formatMem(pRow.memMb)
                                            color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12
                                        }
                                    }

                                    Item {
                                        width: parent.width * 0.14; height: 32
                                        Text {
                                            visible: !pRow.showEnd
                                            anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                                            text: String(pRow.pid)
                                            color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                        }
                                        Rectangle {
                                            visible: pRow.showEnd
                                            z: 10
                                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                            width: 44; height: 22; radius: 4
                                            color: endM.containsMouse ? Theme.gold : Theme.red
                                            border.color: Theme.ink; border.width: 1.5
                                            Text { anchors.centerIn: parent; text: "END"; color: endM.containsMouse ? Theme.ink : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                            MouseArea {
                                                id: endM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const pidArr = pRow.pidsCsv ? pRow.pidsCsv.split(",").map(Number) : [pRow.pid]
                                                    win.selectedPid = pRow.pid
                                                    win.selectedPids = pidArr
                                                    win.selectedProcName = pRow.isGroup ? (pRow.name + " (" + pRow.childCount + ")") : pRow.name
                                                    win.dialogKind = "end"
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------- 2) PERFORMANCE ----------
            ManiaSlideItem {
                anchors.fill: parent
                visible: TaskMgr.currentPage === "performance"
                token: win.pageToken; dir: 1; active: TaskMgr.currentPage === "performance"
                delay: 0; duration: 220; distance: 48

                Row {
                    anchors.fill: parent; spacing: 14
                    readonly property real leftColW: Math.max(185, Math.min(232, Math.round(width * 0.27)))

                    Column {
                        width: parent.leftColW; height: parent.height; spacing: 10
                        Repeater {
                            model: [
                                { id: "cpu",     title: "CPU",     sub: TaskMgr.cpuPct.toFixed(1) + "%  " + TaskMgr.cpuGhz.toFixed(2) + " GHz", col: Theme.cyan,  fill: Qt.alpha(Theme.cyan, 0.27), data: TaskMgr.cpuHist },
                                { id: "memory",  title: "Memory",  sub: (TaskMgr.memUsedMb/1024).toFixed(1) + "/" + (TaskMgr.memTotalMb/1024).toFixed(1) + " GB", col: Theme.gold, fill: Qt.alpha(Theme.gold, 0.27), data: TaskMgr.memHist },
                                { id: "disk",    title: "Disk",    sub: TaskMgr.diskActivePct.toFixed(0) + "% active", col: Theme.green, fill: Qt.alpha(Theme.green, 0.27), data: TaskMgr.diskHist },
                                { id: "network", title: "Network", sub: "R:" + TaskMgr.formatRate(TaskMgr.netRxKbps), col: Theme.red, fill: Qt.alpha(Theme.red, 0.27), data: TaskMgr.netHist }
                            ]
                            Rectangle {
                                id: perfCard
                                required property var modelData
                                readonly property bool active: TaskMgr.perfView === modelData.id
                                width: parent.width; height: 84
                                color: active ? Theme.blue : Theme.ink
                                border.color: active ? Theme.gold : Theme.ink; border.width: active ? 3 : 2
                                Row {
                                    anchors.fill: parent; anchors.margins: 8; spacing: 10
                                    PerfGraph { width: 62; height: 64; samples: perfCard.modelData.data; strokeColor: perfCard.modelData.col; fillColor: perfCard.modelData.fill; showGrid: false }
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter; width: parent.width - 74; spacing: 3
                                        Text { text: perfCard.modelData.title; color: perfCard.active ? Theme.gold : Theme.white; font.family: Theme.logoFamily; font.pixelSize: 13 }
                                        Text { width: parent.width; text: perfCard.modelData.sub; elide: Text.ElideRight; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                    }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: TaskMgr.perfView = perfCard.modelData.id }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width - parent.leftColW - 14; height: parent.height
                        color: Theme.ink; border.color: Theme.ink; border.width: 3
                        Column {
                            anchors.fill: parent; anchors.margins: 18; spacing: 12
                            Item {
                                width: parent.width; height: 34
                                CutoutText {
                                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                    text: TaskMgr.perfView.toUpperCase()
                                    color: TaskMgr.perfView === "cpu" ? Theme.cyan : (TaskMgr.perfView === "memory" ? Theme.gold : (TaskMgr.perfView === "disk" ? Theme.green : Theme.red))
                                    outlineColor: Theme.ink; shadowColor: Theme.ink; outlineWidth: 2; shadowX: 1.5; shadowY: 2; shadowSteps: 1
                                    font.family: Theme.titleFamily; font.pixelSize: 26
                                }
                                Text {
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(80, parent.width - 180); horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                                    text: TaskMgr.perfView === "cpu" ? TaskMgr.cpuModel : (TaskMgr.perfView === "memory" ? (TaskMgr.memTotalMb/1024).toFixed(1) + " GB RAM" : (TaskMgr.perfView === "disk" ? "/ (" + TaskMgr.diskTotalGb + " GB)" : TaskMgr.netIface))
                                    color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                }
                            }
                            PerfGraph {
                                width: parent.width; height: Math.max(160, parent.height - 208)
                                samples: TaskMgr.perfView === "cpu" ? TaskMgr.cpuHist : (TaskMgr.perfView === "memory" ? TaskMgr.memHist : (TaskMgr.perfView === "disk" ? TaskMgr.diskHist : TaskMgr.netHist))
                                strokeColor: TaskMgr.perfView === "cpu" ? Theme.cyan : (TaskMgr.perfView === "memory" ? Theme.gold : (TaskMgr.perfView === "disk" ? Theme.green : Theme.red))
                                fillColor: TaskMgr.perfView === "cpu" ? Qt.alpha(Theme.cyan, 0.27) : (TaskMgr.perfView === "memory" ? Qt.alpha(Theme.gold, 0.27) : (TaskMgr.perfView === "disk" ? Qt.alpha(Theme.green, 0.27) : Qt.alpha(Theme.red, 0.27)))
                                showGrid: true
                            }
                            Item {
                                width: parent.width; height: 14
                                Text { anchors.left: parent.left; text: "60 seconds"; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                Text { anchors.right: parent.right; text: TaskMgr.perfView === "network" ? ("Scale: " + TaskMgr.netScaleLabel) : "100% scale"; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                            }
                            Grid {
                                width: parent.width
                                columns: width >= 440 ? 3 : 2
                                rowSpacing: 10; columnSpacing: 20
                                Repeater {
                                    model: {
                                        if (TaskMgr.perfView === "cpu") return [
                                            { k: "Utilization", v: TaskMgr.cpuPct.toFixed(1) + "%" }, { k: "Speed", v: TaskMgr.cpuGhz.toFixed(2) + " GHz" },
                                            { k: "Cores", v: String(TaskMgr.cpuCores) }, { k: "Processes", v: String(TaskMgr.procCount) },
                                            { k: "Threads", v: String(TaskMgr.threadCount) }, { k: "Up time", v: TaskMgr.uptimeText }
                                        ]
                                        if (TaskMgr.perfView === "memory") return [
                                            { k: "In use", v: (TaskMgr.memUsedMb/1024).toFixed(2) + " GB" }, { k: "Available", v: (TaskMgr.memAvailMb/1024).toFixed(2) + " GB" },
                                            { k: "Cached", v: (TaskMgr.memCachedMb/1024).toFixed(2) + " GB" }, { k: "Total", v: (TaskMgr.memTotalMb/1024).toFixed(2) + " GB" },
                                            { k: "Swap used", v: (TaskMgr.swapUsedMb/1024).toFixed(2) + " GB" }, { k: "Swap total", v: (TaskMgr.swapTotalMb/1024).toFixed(2) + " GB" }
                                        ]
                                        if (TaskMgr.perfView === "disk") return [
                                            { k: "Active time", v: TaskMgr.diskActivePct.toFixed(1) + "%" }, { k: "Read speed", v: TaskMgr.formatRate(TaskMgr.diskReadKbps) },
                                            { k: "Write speed", v: TaskMgr.formatRate(TaskMgr.diskWriteKbps) }, { k: "Used", v: TaskMgr.diskUsedGb + " GB" },
                                            { k: "Free", v: TaskMgr.diskFreeGb + " GB" }, { k: "Capacity", v: TaskMgr.diskTotalGb + " GB" }
                                        ]
                                        return [
                                            { k: "Interface", v: TaskMgr.netIface }, { k: "Receive", v: TaskMgr.formatRate(TaskMgr.netRxKbps) }, { k: "Send", v: TaskMgr.formatRate(TaskMgr.netTxKbps) }
                                        ]
                                    }
                                    Column {
                                        required property var modelData; spacing: 2
                                        Text { text: modelData.k; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                        Text { text: modelData.v; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 16; font.bold: true }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------- 3) APP HISTORY ----------
            ManiaSlideItem {
                anchors.fill: parent; visible: TaskMgr.currentPage === "history"
                token: win.pageToken; dir: 1; active: TaskMgr.currentPage === "history"; delay: 0; duration: 220; distance: 48
                Rectangle {
                    anchors.fill: parent; color: Theme.ink; border.color: Theme.ink; border.width: 3
                    Rectangle {
                        id: hHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            Text { width: parent.width * 0.42; anchors.verticalCenter: parent.verticalCenter; text: "Name"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                            Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: "CPU time"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                            Text { width: parent.width * 0.18; anchors.verticalCenter: parent.verticalCenter; text: "Peak CPU"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                            Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: "Peak Memory"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                        }
                    }
                    ManiaScrollBar { flick: histList }
                    ListView {
                        id: histList
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: hHdr.bottom; anchors.bottom: parent.bottom; clip: true
                        model: TaskMgr.appHistoryList
                        delegate: Rectangle {
                            required property var modelData; required property int index
                            width: ListView.view.width; height: 30; color: index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                Row {
                                    width: parent.width * 0.42; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                    readonly property string ic: win.resolveProcIcon(modelData.name, "")
                                    IconImage { visible: parent.ic.length > 0; source: parent.ic; implicitSize: 18; anchors.verticalCenter: parent.verticalCenter }
                                    PixelIcon { visible: parent.ic.length === 0; kind: "star"; size: 15; color: Theme.gold; anchors.verticalCenter: parent.verticalCenter }
                                    Text { text: modelData.name; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12; elide: Text.ElideRight; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter }
                                }
                                Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: win.formatCpuTime(modelData.cpuSum); color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                                Text { width: parent.width * 0.18; anchors.verticalCenter: parent.verticalCenter; text: modelData.peakCpu.toFixed(1) + "%"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                                Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: TaskMgr.formatMem(modelData.peakMemMb); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                            }
                        }
                    }
                }
            }

            // ---------- 4) STARTUP APPS (enable / disable just like Windows!) ----------
            ManiaSlideItem {
                anchors.fill: parent; visible: TaskMgr.currentPage === "startup"
                token: win.pageToken; dir: 1; active: TaskMgr.currentPage === "startup"; delay: 0; duration: 220; distance: 48
                Column {
                    anchors.fill: parent; spacing: 10
                    Row {
                        spacing: 10
                        ManiaButton {
                            text: "ENABLE"
                            accent: true
                            enabled: !!win.selectedStartup && !win.selectedStartup.enabled
                            opacity: enabled ? 1 : 0.45
                            fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2
                            onClicked: TaskMgr.setStartupEnabled(win.selectedStartup, true)
                        }
                        ManiaButton {
                            text: "DISABLE"
                            danger: true
                            enabled: !!win.selectedStartup && win.selectedStartup.enabled
                            opacity: enabled ? 1 : 0.45
                            fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2
                            onClicked: TaskMgr.setStartupEnabled(win.selectedStartup, false)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.selectedStartup ? ("Selected: " + win.selectedStartup.name) : "Select a startup app or click its status pill"
                            color: Theme.textOnCanvas; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                        }
                    }
                    Rectangle {
                        width: parent.width; height: parent.height - 46; color: Theme.ink; border.color: Theme.ink; border.width: 3
                        Rectangle {
                            id: stHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                Text { width: parent.width * 0.28; anchors.verticalCenter: parent.verticalCenter; text: "Name"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                Text { width: parent.width * 0.12; anchors.verticalCenter: parent.verticalCenter; text: "Source"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                Text { width: parent.width * 0.18; anchors.verticalCenter: parent.verticalCenter; text: "Status"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                Text { width: parent.width * 0.42; anchors.verticalCenter: parent.verticalCenter; text: "Command"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                            }
                        }
                        ManiaScrollBar { flick: startList }
                        ListView {
                            id: startList
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: stHdr.bottom; anchors.bottom: parent.bottom; clip: true
                            model: win.filteredStartup
                            boundsBehavior: Flickable.StopAtBounds
                            delegate: Rectangle {
                                id: stRow
                                required property var modelData; required property int index
                                readonly property bool sel: !!win.selectedStartup && win.selectedStartup.file === modelData.file
                                width: ListView.view.width; height: 32; color: sel ? Theme.blue : (index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt)

                                MouseArea {
                                    anchors.fill: parent; z: 0; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.selectedStartup = stRow.modelData
                                }
                                Row {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; z: 1
                                    Text { width: parent.width * 0.28; anchors.verticalCenter: parent.verticalCenter; text: stRow.modelData.name; elide: Text.ElideRight; color: stRow.sel ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                                    Text { width: parent.width * 0.12; anchors.verticalCenter: parent.verticalCenter; text: stRow.modelData.source; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                    Item {
                                        width: parent.width * 0.18; height: 32
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 76; height: 22; radius: 4
                                            color: stRow.modelData.enabled ? Theme.green : Theme.red
                                            border.color: Theme.ink; border.width: 1.5
                                            Text { anchors.centerIn: parent; text: stRow.modelData.enabled ? "Enabled" : "Disabled"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    win.selectedStartup = stRow.modelData
                                                    TaskMgr.setStartupEnabled(stRow.modelData, !stRow.modelData.enabled)
                                                }
                                            }
                                        }
                                    }
                                    Text { width: parent.width * 0.42; anchors.verticalCenter: parent.verticalCenter; text: stRow.modelData.cmd; elide: Text.ElideRight; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                }
                            }
                        }
                    }
                }
            }

            // ---------- 5) USERS ----------
            ManiaSlideItem {
                anchors.fill: parent; visible: TaskMgr.currentPage === "users"
                token: win.pageToken; dir: 1; active: TaskMgr.currentPage === "users"; delay: 0; duration: 220; distance: 48
                Rectangle {
                    anchors.fill: parent; color: Theme.ink; border.color: Theme.ink; border.width: 3
                    Rectangle {
                        id: uHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            Text { width: parent.width * 0.36; anchors.verticalCenter: parent.verticalCenter; text: "User"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                            Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: "Processes"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                            Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: "CPU"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                            Text { width: parent.width * 0.24; anchors.verticalCenter: parent.verticalCenter; text: "Memory"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                        }
                    }
                    ManiaScrollBar { flick: usersList }
                    ListView {
                        id: usersList
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: uHdr.bottom; anchors.bottom: parent.bottom; clip: true
                        model: TaskMgr.users
                        delegate: Rectangle {
                            required property var modelData; required property int index
                            width: ListView.view.width; height: 32; color: index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                Text { width: parent.width * 0.36; anchors.verticalCenter: parent.verticalCenter; text: TaskMgr.showFullAccount ? (modelData.user + " (local)") : modelData.user; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true }
                                Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: String(modelData.procs); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                                Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: modelData.cpu.toFixed(1) + "%"; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                                Text { width: parent.width * 0.24; anchors.verticalCenter: parent.verticalCenter; text: TaskMgr.formatMem(modelData.memMb); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                            }
                        }
                    }
                }
            }

            // ---------- 6) DETAILS ----------
            ManiaSlideItem {
                anchors.fill: parent; visible: TaskMgr.currentPage === "details"
                token: win.pageToken; dir: 1; active: TaskMgr.currentPage === "details"; delay: 0; duration: 220; distance: 48
                Rectangle {
                    anchors.fill: parent; color: Theme.ink; border.color: Theme.ink; border.width: 3
                    Rectangle {
                        id: dHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            Text { width: parent.width * 0.22; anchors.verticalCenter: parent.verticalCenter; text: "Name" + win.sortArrow("name"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; MouseArea { anchors.fill: parent; onClicked: win.toggleSort("name") } }
                            Text { width: parent.width * 0.08; anchors.verticalCenter: parent.verticalCenter; text: "PID" + win.sortArrow("pid"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; MouseArea { anchors.fill: parent; onClicked: win.toggleSort("pid") } }
                            Text { width: parent.width * 0.11; anchors.verticalCenter: parent.verticalCenter; text: "Status"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { width: parent.width * 0.11; anchors.verticalCenter: parent.verticalCenter; text: "User"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { width: parent.width * 0.08; anchors.verticalCenter: parent.verticalCenter; text: "CPU" + win.sortArrow("cpu"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; MouseArea { anchors.fill: parent; onClicked: win.toggleSort("cpu") } }
                            Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: "Memory" + win.sortArrow("memMb"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; MouseArea { anchors.fill: parent; onClicked: win.toggleSort("memMb") } }
                            Text { width: parent.width * 0.27; anchors.verticalCenter: parent.verticalCenter; text: "Command line"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                        }
                    }
                    ManiaScrollBar { flick: detList }
                    ListView {
                        id: detList
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: dHdr.bottom; anchors.bottom: parent.bottom; clip: true
                        model: win.filteredProcs
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: Rectangle {
                            id: dRow
                            required property var modelData
                            required property int index
                            readonly property int pid: modelData.pid
                            readonly property string name: modelData.name
                            readonly property string user: modelData.user
                            readonly property string status: modelData.status
                            readonly property real cpu: modelData.cpu
                            readonly property real memMb: modelData.memMb
                            readonly property string cmd: modelData.cmd
                            readonly property bool sel: win.selectedPid === pid
                            readonly property string iconUrl: win.resolveProcIcon(name, cmd)
                            width: ListView.view.width; height: 28; color: sel ? Theme.blue : (index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt)
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                Row {
                                    width: parent.width * 0.22; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                    IconImage { visible: dRow.iconUrl.length > 0; source: dRow.iconUrl; implicitSize: 16; anchors.verticalCenter: parent.verticalCenter }
                                    PixelIcon { visible: dRow.iconUrl.length === 0; kind: dRow.user === "root" ? "ring" : "star"; size: 14; color: dRow.user === "root" ? Theme.cyan : Theme.gold; anchors.verticalCenter: parent.verticalCenter }
                                    Text { width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter; text: dRow.name; elide: Text.ElideRight; color: dRow.sel ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                }
                                Text { width: parent.width * 0.08; anchors.verticalCenter: parent.verticalCenter; text: String(dRow.pid); color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                Text { width: parent.width * 0.11; anchors.verticalCenter: parent.verticalCenter; text: dRow.status; elide: Text.ElideRight; color: dRow.status === "Running" ? Theme.green : Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                Text { width: parent.width * 0.11; anchors.verticalCenter: parent.verticalCenter; text: dRow.user; elide: Text.ElideRight; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                Text { width: parent.width * 0.08; anchors.verticalCenter: parent.verticalCenter; text: dRow.cpu.toFixed(1); color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: TaskMgr.formatMem(dRow.memMb); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                Text { width: parent.width * 0.27; anchors.verticalCenter: parent.verticalCenter; text: dRow.cmd; elide: Text.ElideRight; color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                            }
                            MouseArea {
                                anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                                onClicked: (m) => {
                                    win.selectedPid = dRow.pid; win.selectedProcName = dRow.name
                                    if (m.button === Qt.RightButton) {
                                        const pt = mapToItem(rootFrame, m.x, m.y)
                                        win.openContextMenu(dRow.pid, [dRow.pid], dRow.name, pt.x, pt.y, "", false)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------- 7) SERVICES (Start / Stop / Restart + Enable / Disable boot!) ----------
            ManiaSlideItem {
                anchors.fill: parent; visible: TaskMgr.currentPage === "services"
                token: win.pageToken; dir: 1; active: TaskMgr.currentPage === "services"; delay: 0; duration: 220; distance: 48
                Column {
                    anchors.fill: parent; spacing: 10
                    Flow {
                        width: parent.width; spacing: 8
                        ManiaButton { text: "START"; accent: true; enabled: win.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(win.selectedUnit, "start", win.selectedUnitScope) }
                        ManiaButton { text: "STOP"; danger: true; enabled: win.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(win.selectedUnit, "stop", win.selectedUnitScope) }
                        ManiaButton { text: "RESTART"; quiet: true; enabled: win.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(win.selectedUnit, "restart", win.selectedUnitScope) }
                        ManiaButton { text: "ENABLE"; accent: true; enabled: win.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(win.selectedUnit, "enable", win.selectedUnitScope) }
                        ManiaButton { text: "DISABLE"; danger: true; enabled: win.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(win.selectedUnit, "disable", win.selectedUnitScope) }
                    }
                    Rectangle {
                        width: parent.width; height: parent.height - 46; color: Theme.ink; border.color: Theme.ink; border.width: 3
                        Rectangle {
                            id: sHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                Text { width: parent.width * 0.26; anchors.verticalCenter: parent.verticalCenter; text: "Name"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: "Status"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: "Startup"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                Text { width: parent.width * 0.48; anchors.verticalCenter: parent.verticalCenter; text: "Description"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                            }
                        }
                        ManiaScrollBar { flick: svcList }
                        ListView {
                            id: svcList
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: sHdr.bottom; anchors.bottom: parent.bottom; clip: true
                            model: win.filteredServices
                            boundsBehavior: Flickable.StopAtBounds
                            delegate: Rectangle {
                                id: sRow
                                required property var modelData; required property int index
                                readonly property bool sel: win.selectedUnit === modelData.unit
                                width: ListView.view.width; height: 28; color: sel ? Theme.blue : (index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt)
                                Row {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                    Text { width: parent.width * 0.26; anchors.verticalCenter: parent.verticalCenter; text: sRow.modelData.name; elide: Text.ElideRight; color: sRow.sel ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                                    Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: sRow.modelData.status; color: sRow.modelData.status === "Running" ? Theme.green : Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: sRow.modelData.status === "Running" }
                                    Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: sRow.modelData.startup || "Static"; color: sRow.modelData.startup === "Enabled" ? Theme.cyan : (sRow.modelData.startup === "Disabled" ? Theme.red : Theme.muted); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: sRow.modelData.startup === "Enabled" }
                                    Text { width: parent.width * 0.48; anchors.verticalCenter: parent.verticalCenter; text: sRow.modelData.desc; elide: Text.ElideRight; color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        win.selectedUnit = sRow.modelData.unit
                                        win.selectedUnitScope = sRow.modelData.scope || "system"
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------- 8) SETTINGS (auto-height cards so wrapped buttons NEVER clip!) ----------
            ManiaSlideItem {
                anchors.fill: parent; visible: TaskMgr.currentPage === "settings"
                token: win.pageToken; dir: 1; active: TaskMgr.currentPage === "settings"; delay: 0; duration: 220; distance: 48

                ManiaScrollBar { flick: tmSetFlick }
                Flickable {
                    id: tmSetFlick
                    anchors.fill: parent; contentHeight: setCol.implicitHeight + 28; clip: true
                    Column {
                        id: setCol; width: parent.width - 6; spacing: 14

                        CutoutText {
                            text: "SETTINGS"; color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                            outlineWidth: 2.6; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                            font.family: Theme.titleFamily; font.pixelSize: 28
                        }

                        Card {
                            width: parent.width; height: spdCol.implicitHeight + 36; slant: 14; padding: 16; shadowVisible: true; shadowColor: Theme.crimson; shadowX: 4; shadowY: 4
                            Column {
                                id: spdCol; width: parent.width; spacing: 10
                                Text { text: "Real time update speed"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true }
                                Flow {
                                    width: parent.width; spacing: 10
                                    Repeater {
                                        model: [{ id: "high", lbl: "High (0.5s)" }, { id: "normal", lbl: "Normal (1s)" }, { id: "low", lbl: "Low (2s)" }, { id: "paused", lbl: "Paused" }]
                                        ManiaButton { required property var modelData; text: modelData.lbl; accent: TaskMgr.updateSpeed === modelData.id; quiet: TaskMgr.updateSpeed !== modelData.id; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.updateSpeed = modelData.id; TaskMgr.saveSettings() } }
                                    }
                                }
                            }
                        }

                        Card {
                            width: parent.width; height: pgCol.implicitHeight + 36; slant: 14; padding: 16; shadowVisible: true; shadowColor: Theme.blue; shadowX: 4; shadowY: 4
                            Column {
                                id: pgCol; width: parent.width; spacing: 10
                                Text { text: "Default start page"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true }
                                Flow {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: ["processes", "performance", "history", "startup", "users", "details", "services"]
                                        ManiaButton { required property string modelData; text: modelData.toUpperCase(); accent: TaskMgr.defaultPage === modelData; quiet: TaskMgr.defaultPage !== modelData; fontSize: 11; barHeight: 24; popRoom: 8; slant: 6; shadowSize: 2; onClicked: { TaskMgr.defaultPage = modelData; TaskMgr.saveSettings() } }
                                    }
                                }
                            }
                        }

                        Card {
                            width: parent.width; height: memCol.implicitHeight + 36; slant: 14; padding: 16; shadowVisible: true; shadowColor: Theme.green; shadowX: 4; shadowY: 4
                            Column {
                                id: memCol; width: parent.width; spacing: 10
                                Text { text: "Memory values display unit"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true }
                                Flow {
                                    width: parent.width; spacing: 10
                                    Repeater {
                                        model: ["MB", "GB", "percent"]
                                        ManiaButton { required property string modelData; text: modelData === "percent" ? "PERCENT %" : modelData; accent: TaskMgr.memoryUnit === modelData; quiet: TaskMgr.memoryUnit !== modelData; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.memoryUnit = modelData; TaskMgr.saveSettings() } }
                                    }
                                }
                            }
                        }

                        Card {
                            width: parent.width; height: wmCol.implicitHeight + 36; slant: 14; padding: 16; shadowVisible: true; shadowColor: Theme.gold; shadowX: 4; shadowY: 4
                            Column {
                                id: wmCol; width: parent.width; spacing: 10
                                Text { text: "Window management & display"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true }
                                Flow {
                                    width: parent.width; spacing: 12
                                    ManiaButton { text: TaskMgr.showFullAccount ? "FULL ACCOUNT: ON" : "FULL ACCOUNT: OFF"; accent: TaskMgr.showFullAccount; quiet: !TaskMgr.showFullAccount; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.showFullAccount = !TaskMgr.showFullAccount; TaskMgr.saveSettings() } }
                                    ManiaButton { text: TaskMgr.minimizeOnUse ? "MINIMIZE ON USE: ON" : "MINIMIZE ON USE: OFF"; accent: TaskMgr.minimizeOnUse; quiet: !TaskMgr.minimizeOnUse; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.minimizeOnUse = !TaskMgr.minimizeOnUse; TaskMgr.saveSettings() } }
                                    ManiaButton { text: TaskMgr.alwaysOnTop ? "ALWAYS ON TOP: ON" : "ALWAYS ON TOP: OFF"; accent: TaskMgr.alwaysOnTop; quiet: !TaskMgr.alwaysOnTop; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.alwaysOnTop = !TaskMgr.alwaysOnTop; TaskMgr.saveSettings() } }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ==================== RIGHT-CLICK CONTEXT MENU ====================
        MouseArea {
            visible: win.ctxOpen
            anchors.fill: parent
            z: 90
            onClicked: win.ctxOpen = false
        }
        Rectangle {
            visible: win.ctxOpen
            x: win.ctxX; y: win.ctxY; z: 95
            width: 196
            height: ctxCol.implicitHeight + 16
            color: Theme.ink; border.color: Theme.gold; border.width: 2.5

            Column {
                id: ctxCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                spacing: 4

                Text { text: win.ctxName + " (" + win.ctxPid + ")"; elide: Text.ElideRight; width: parent.width; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                Rectangle { width: parent.width; height: 2; color: Theme.blue }

                Repeater {
                    model: (win.ctxIsGroup
                        ? [{ lbl: "Expand / Collapse", act: "expand", col: Theme.gold }]
                        : []).concat([
                        { lbl: win.ctxIsGroup ? "End app group" : "End task",   act: "end",   col: Theme.white },
                        { lbl: win.ctxIsGroup ? "Force kill group" : "Force kill", act: "kill", col: Theme.red },
                        { lbl: "Copy PID", act: "copy", col: Theme.cyan }
                    ])
                    Rectangle {
                        required property var modelData
                        width: parent.width; height: 26
                        color: cmM.containsMouse ? Theme.blue : "transparent"
                        Text { anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: modelData.lbl; color: modelData.col; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                        MouseArea {
                            id: cmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.ctxOpen = false
                                if (modelData.act === "expand") win.toggleGroup(win.ctxGroupKey)
                                else if (modelData.act === "end") { TaskMgr.endTasks(win.ctxPids, false, win.ctxName); if (TaskMgr.minimizeOnUse) TaskMgr.open = false }
                                else if (modelData.act === "kill") { TaskMgr.endTasks(win.ctxPids, true, win.ctxName); if (TaskMgr.minimizeOnUse) TaskMgr.open = false }
                                else if (modelData.act === "copy") Clipboard.copyText(String(win.ctxPid), "PID")
                            }
                        }
                    }
                }
            }
        }

        // ==================== INLINE DIALOGS: RUN NEW TASK / END TASK ====================
        Rectangle {
            visible: win.dialogKind !== ""
            anchors.fill: parent; z: 100
            color: Qt.alpha(Theme.dim, 0.53)
            MouseArea { anchors.fill: parent; onClicked: win.dialogKind = "" }

            Card {
                anchors.centerIn: parent
                width: Math.min(440, rootFrame.width - 48); height: 196; slant: 18; padding: 22
                shadowVisible: true; shadowColor: win.dialogKind === "end" ? Theme.red : Theme.crimson; shadowX: 8; shadowY: 8

                Column {
                    visible: win.dialogKind === "run"; anchors.fill: parent; spacing: 14
                    CutoutText { text: "CREATE NEW TASK"; color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink; outlineWidth: 2.2; shadowX: 1.5; shadowY: 2; shadowSteps: 1; font.family: Theme.titleFamily; font.pixelSize: 22 }
                    Rectangle {
                        width: parent.width; height: 34; color: Theme.tagFill; border.color: Theme.gold; border.width: 2
                        TextInput { id: runInput; anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; verticalAlignment: Text.AlignVCenter; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 14; onAccepted: { TaskMgr.runTask(runInput.text); win.dialogKind = "" } }
                        Text { anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; visible: runInput.text.length === 0; text: "Type the name of a program or command..."; color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                    }
                    Row {
                        anchors.right: parent.right; spacing: 10
                        ManiaButton { text: "OK"; accent: true; fontSize: 13; barHeight: 26; popRoom: 8; slant: 7; shadowSize: 3; onClicked: { TaskMgr.runTask(runInput.text); win.dialogKind = "" } }
                        ManiaButton { text: "CANCEL"; quiet: true; fontSize: 13; barHeight: 26; popRoom: 8; slant: 7; shadowSize: 3; onClicked: win.dialogKind = "" }
                    }
                }

                Column {
                    visible: win.dialogKind === "end"; anchors.fill: parent; spacing: 14
                    CutoutText { text: "END TASK?"; color: Theme.red; outlineColor: Theme.ink; shadowColor: Theme.ink; outlineWidth: 2.2; shadowX: 1.5; shadowY: 2; shadowSteps: 1; font.family: Theme.titleFamily; font.pixelSize: 24 }
                    Text { width: parent.width; wrapMode: Text.Wrap; text: win.selectedPids.length > 1 ? ("Terminate " + win.selectedProcName + " — " + win.selectedPids.length + " processes?") : ("Terminate " + win.selectedProcName + " (PID " + win.selectedPid + ")?"); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 14 }
                    Row {
                        anchors.right: parent.right; spacing: 10
                        ManiaButton { text: "END TASK"; accent: true; fontSize: 12; barHeight: 26; popRoom: 8; slant: 7; shadowSize: 3; onClicked: { TaskMgr.endTasks(win.selectedPids.length > 0 ? win.selectedPids : [win.selectedPid], false, win.selectedProcName); win.selectedPid = -1; win.selectedPids = []; win.dialogKind = ""; if (TaskMgr.minimizeOnUse) TaskMgr.open = false } }
                        ManiaButton { text: "FORCE KILL"; danger: true; fontSize: 12; barHeight: 26; popRoom: 8; slant: 7; shadowSize: 3; onClicked: { TaskMgr.endTasks(win.selectedPids.length > 0 ? win.selectedPids : [win.selectedPid], true, win.selectedProcName); win.selectedPid = -1; win.selectedPids = []; win.dialogKind = ""; if (TaskMgr.minimizeOnUse) TaskMgr.open = false } }
                        ManiaButton { text: "CANCEL"; quiet: true; fontSize: 12; barHeight: 26; popRoom: 8; slant: 7; shadowSize: 3; onClicked: win.dialogKind = "" }
                    }
                }
            }
        }

        Timer { id: runFocusTimer; interval: 30; onTriggered: runInput.forceActiveFocus() }
    }
}
