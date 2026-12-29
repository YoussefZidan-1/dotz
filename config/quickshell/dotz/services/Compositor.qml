pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Thin compositor adapter isolating Hyprland-specific APIs from the rest of dotz.
// Future backends (Sway, Niri, River) can swap this single file without touching
// ShellState, LockScreen, Drawers, TaskManager, or plugins.
Singleton {
    id: root

    readonly property string backend: "hyprland"
    readonly property string focusedMonitorName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    readonly property var workspaces: Hyprland.workspaces ? Hyprland.workspaces.values : []
    readonly property var toplevels: Hyprland.toplevels ? Hyprland.toplevels.values : []
    readonly property var activeToplevel: Hyprland.activeToplevel || null
    readonly property int activeWorkspaceId: {
        const m = Hyprland.focusedMonitor
        return (m && m.activeWorkspace) ? m.activeWorkspace.id : 1
    }

    signal rawEvent(string name)
    signal layoutChanged(string layout)

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (!ev || !ev.name) return
            const n = String(ev.name)
            root.rawEvent(n)
            if (n === "fullscreen" || n === "workspacev2" || n === "activewindowv2" || n === "closewindow") {
                fsCheckTimer.restart()
            }
            if (n === "activelayout" && ev.data) {
                const parts = String(ev.data).split(",")
                const rawLay = (parts.length >= 2 ? parts[1] : parts[0]).trim()
                const shortLay = rawLay.length > 0 ? rawLay.split(" ")[0].slice(0, 3).toUpperCase() : ""
                if (shortLay.length > 0 && shortLay !== root.kbLayout) {
                    root.kbLayout = shortLay
                    root.layoutChanged(shortLay)
                }
            }
        }
    }

    property bool capsLockOn: false
    property bool numLockOn: false
    property string kbLayout: ""
    property bool pollKeyboard: false
    property int nightLightTemp: 4200
    property bool focusedFullscreen: false

    Component.onCompleted: fsCheckTimer.restart()

    Timer {
        id: fsCheckTimer
        interval: 60
        onTriggered: if (!fsProc.running) fsProc.running = true
    }

    Process {
        id: fsProc
        command: ["hyprctl", "-j", "activewindow"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw || raw === "{}") {
                    root.focusedFullscreen = false
                    return
                }
                try {
                    const win = JSON.parse(raw)
                    // Hyprland fullscreen: 0=none, 1=maximized, 2=true fullscreen (3=both)
                    root.focusedFullscreen = (Number(win && win.fullscreen) || 0) >= 2
                } catch (e) {
                    root.focusedFullscreen = false
                }
            }
        }
    }

    function switchLayout() {
        Quickshell.execDetached(["sh", "-c", "hyprctl switchxkblayout current next >/dev/null 2>&1 || true"])
        Qt.callLater(root.queryKeyboardState)
    }

    function focusedScreen() {
        const name = root.focusedMonitorName
        const list = Quickshell.screens
        return list.find(s => s.name === name) ?? list[0] ?? null
    }

    function _normAddr(tl) {
        if (!tl) return ""
        const raw0 = (tl.lastIpcObject && tl.lastIpcObject.address) || tl.address || ""
        let raw = String(raw0).trim().replace(/^address:/i, "")
        if (!raw) return ""
        if (!raw.startsWith("0x") && !raw.startsWith("0X")) raw = "0x" + raw
        if (!/^0x[0-9a-fA-F]+$/.test(raw)) return ""
        return "address:" + raw
    }

    function _luaEscape(s) {
        return String(s || "").replace(/\\/g, "\\\\").replace(/"/g, "\\\"").replace(/\r/g, "").replace(/\n/g, "")
    }

    function dispatch(luaExpr) {
        Hyprland.dispatch(luaExpr)
    }

    function focusWorkspace(id) {
        const wid = Math.round(Number(id) || 0)
        if (wid === 0) return
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + wid + " })")
    }

    function focusToplevel(tl) {
        if (!tl) return
        const addr = root._normAddr(tl)
        if (addr) Hyprland.dispatch('hl.dsp.focus({ window = "' + addr + '" })')
        else if (tl.activate) tl.activate()
    }

    function closeToplevel(tl) {
        if (!tl) return
        const addr = root._normAddr(tl)
        if (addr) Hyprland.dispatch('hl.dsp.window.close({ window = "' + addr + '" })')
    }

    function moveToplevelToWorkspace(tl, wsId) {
        if (!tl) return
        const addr = root._normAddr(tl)
        const wid = Math.round(Number(wsId) || 0)
        if (addr && wid !== 0) {
            Hyprland.dispatch('hl.dsp.window.move({ window = "' + addr + '", workspace = ' + wid + ', silent = true })')
        }
    }

    function toggleToplevelFloating(tl) {
        if (!tl) return
        const addr = root._normAddr(tl)
        if (addr) Hyprland.dispatch('hl.dsp.window.float({ window = "' + addr + '" })')
    }

    function toggleToplevelFullscreen(tl) {
        if (!tl) return
        const addr = root._normAddr(tl)
        if (addr) Hyprland.dispatch('hl.dsp.window.fullscreen({ window = "' + addr + '" })')
    }

    function pinToplevel(tl) {
        if (!tl) return
        const addr = root._normAddr(tl)
        if (addr) Hyprland.dispatch('hl.dsp.window.pin({ window = "' + addr + '" })')
    }

    function killToplevelPid(tl) {
        if (!tl) return
        const pid = Number(tl.lastIpcObject && tl.lastIpcObject.pid) || 0
        if (pid > 1) {
            Quickshell.execDetached(["kill", "-9", String(pid)])
            return
        }
        const addr = root._normAddr(tl)
        if (addr) Hyprland.dispatch('hl.dsp.window.kill({ window = "' + addr + '" })')
    }

    function exitSession() {
        Hyprland.dispatch("hl.dsp.exit()")
    }

    function pinWindowByTitle(titleRegex, desiredPinned) {
        if (!titleRegex) return
        const pat = root._luaEscape(titleRegex)
        const cond = (desiredPinned === undefined || desiredPinned === null)
            ? "true"
            : (desiredPinned ? "(not w.pinned)" : "w.pinned")
        const script =
            'for _,w in ipairs(hl.get_windows()) do ' +
            'if w.title and w.title:match("' + pat + '") and ' + cond + ' then ' +
            'hl.dispatch(hl.dsp.window.pin({ window = w })) ' +
            'end end; return "ok"'
        Quickshell.execDetached(["hyprctl", "repl", script])
    }

    function setNightLight(enabled, tempK) {
        const temp = Math.max(1500, Math.min(6500, Math.round(Number(tempK) || root.nightLightTemp || 4200)))
        root.nightLightTemp = temp
        if (enabled) {
            Quickshell.execDetached([
                "sh", "-c",
                "command -v hyprsunset >/dev/null 2>&1 || exit 0; " +
                "if pgrep -x hyprsunset >/dev/null 2>&1; then " +
                "  hyprctl hyprsunset temperature \"$1\" >/dev/null 2>&1 || { pkill -x hyprsunset; sleep 0.08; setsid -f hyprsunset -t \"$1\" >/dev/null 2>&1; }; " +
                "else " +
                "  setsid -f hyprsunset -t \"$1\" >/dev/null 2>&1; " +
                "fi",
                "sh", String(temp)
            ])
        } else {
            Quickshell.execDetached(["pkill", "-x", "hyprsunset"])
        }
    }

    readonly property string nightLightCheckCmd: "pgrep -x hyprsunset >/dev/null 2>&1 && echo 'NIGHT:1' || echo 'NIGHT:0'; "

    function queryKeyboardState() {
        if (!kbProc.running) kbProc.running = true
    }

    Process {
        id: kbProc
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const d = JSON.parse(raw)
                    const kbs = Array.isArray(d.keyboards) ? d.keyboards : []
                    const mainKb = kbs.find(k => k.main) || kbs[0]
                    if (mainKb) {
                        root.capsLockOn = !!mainKb.capsLock
                        root.numLockOn = !!mainKb.numLock
                        const lay = String(mainKb.active_keymap || "")
                        root.kbLayout = lay.length > 0 ? lay.split(" ")[0].slice(0, 3).toUpperCase() : ""
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 600
        repeat: true
        running: root.pollKeyboard
        triggeredOnStart: true
        onTriggered: root.queryKeyboardState()
    }
}
