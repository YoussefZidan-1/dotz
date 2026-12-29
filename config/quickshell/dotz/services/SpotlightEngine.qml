pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "../utils/math.js" as MathUtil
import "../utils/fuzzy.js" as Fuzzy
import "../utils/clipUtils.js" as ClipUtils
import "../utils/snippets.js" as Snippets
import "../utils/nlpQuick.js" as NlpQuick
import "../utils/settingsRegistry.js" as SettingsRegistry
import "../utils/crypto.js" as Crypto

// Unified Smart Spotlight Engine — SINGLE source of truth for EVERY UI skin!
// Powers Sonic Mania, Minecraft Classic, Dotz OS, and community UI plugins.
// Zero resident daemons: fd, pacman, taskmgr-probe, and ssh parsing run strictly on-demand.
Singleton {
    id: root

    readonly property var modes: [
        { id: "apps",      label: "Apps",      prefix: "",      hint: "Search apps, @win, f files, =math, :emoji, >cmd, !g..." },
        { id: "windows",   label: "Windows",   prefix: "@",     hint: "Switch or close open windows..." },
        { id: "files",     label: "Files",     prefix: "f ",    hint: "Fast fd file search in ~..." },
        { id: "emoji",     label: "Emoji",     prefix: ":",     hint: "Search 1,934 emojis + 1,582 kaomojis..." },
        { id: "kaomoji",   label: "Kaomoji",   prefix: "kao ",  hint: "Search 1,582 kaomojis..." },
        { id: "clipboard", label: "Clipboard", prefix: "clip ", hint: "Search clips (#img #link #code #jwt #tag:name)..." },
        { id: "fav",       label: "Vault",     prefix: "fav ",  hint: "Pinned & Argon2id-encrypted Vault..." },
        { id: "snippets",  label: "Snippets",  prefix: "s ",    hint: "Expand snippets ({{date}}, {{uuid}}, {{clipboard}})..." },
        { id: "calc",      label: "Calc",      prefix: "=",     hint: "Math, units, ans, 15% off 240, 2h 35m in min..." },
        { id: "cmd",       label: "Commands",  prefix: ">",     hint: "dotz commands, >note, >alarm, >theme, >skin..." }
    ]

    readonly property var webBangs: ({
        g:    { name: "Google",    url: "https://www.google.com/search?q=" },
        gh:   { name: "GitHub",    url: "https://github.com/search?q=" },
        yt:   { name: "YouTube",   url: "https://www.youtube.com/results?search_query=" },
        arch: { name: "Arch Wiki", url: "https://wiki.archlinux.org/index.php?search=" },
        w:    { name: "Wikipedia", url: "https://en.wikipedia.org/wiki/Special:Search?search=" },
        ddg:  { name: "DuckDuckGo",url: "https://duckduckgo.com/?q=" }
    })

    readonly property string dataDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string frecencyPath: dataDir + "/frecency.json"
    readonly property string historyPath: dataDir + "/spotlight-history.json"
    readonly property string launchScript: Qt.resolvedUrl("../scripts/launch-app.sh").toString().replace(/^file:\/\//, "")
    readonly property string probeBin: Qt.resolvedUrl("../scripts/taskmgr-probe/taskmgr-probe").toString().replace(/^file:\/\//, "")

    property var allEmojis: []
    property var allKaomojis: []
    property bool _emojisLoaded: false
    property bool _kaomojisLoaded: false
    property bool emojisReady: false
    property bool kaomojisReady: false
    property int dataVersion: 0

    // Persistent Frecency, Query History, Recent Emojis & Calc Tape
    property var frecency: ({})
    property var queryHistory: []
    property int _historyCursor: -1
    property var recentEmojis: []
    property var calcTape: []
    property string lastCalcAns: ""

    // On-demand provider results (strictly zero polling when closed!)
    property var fileResults: []
    property string _pendingFileQuery: ""
    property bool fileBusy: false
    property var pkgResults: []
    property string _pendingPkgQuery: ""
    property bool pkgBusy: false
    property var killResults: []
    property double _lastKillRefreshMs: 0
    property var sshHosts: []
    property bool _sshLoaded: false
    property var svcResults: []
    property double _lastSvcRefreshMs: 0
    property var _cachedSettingsIndex: []
    property string _cachedSettingsKey: ""

    property var _appIndex: []
    readonly property var apps: DesktopEntries.applications ? DesktopEntries.applications.values : []

    // ---- Persistence: Frecency & Query History ----
    FileView {
        id: frecencyFile
        path: root.frecencyPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(frecencyFile.text() || "{}")
                if (d && typeof d === "object") root.frecency = d
            } catch (e) {}
        }
        onLoadFailed: Quickshell.execDetached(["mkdir", "-p", root.dataDir])
    }

    FileView {
        id: historyFile
        path: root.historyPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(historyFile.text() || "{}")
                if (Array.isArray(d.queries)) root.queryHistory = d.queries
                if (Array.isArray(d.recentEmojis)) root.recentEmojis = d.recentEmojis
                if (Array.isArray(d.calcTape)) root.calcTape = d.calcTape
                if (d.lastAns) root.lastCalcAns = String(d.lastAns)
            } catch (e) {}
        }
    }

    Timer {
        id: frecencySaveTimer
        interval: 5000
        onTriggered: {
            try {
                // Cap to 300 keys
                const keys = Object.keys(root.frecency)
                if (keys.length > 300) {
                    keys.sort((a, b) => (root.frecency[b].lastTs || 0) - (root.frecency[a].lastTs || 0))
                    const trimmed = {}
                    for (let i = 0; i < 300; i++) trimmed[keys[i]] = root.frecency[keys[i]]
                    root.frecency = trimmed
                }
                frecencyFile.setText(JSON.stringify(root.frecency))
            } catch (e) {}
        }
    }

    Timer {
        id: historySaveTimer
        interval: 2000
        onTriggered: {
            try {
                historyFile.setText(JSON.stringify({
                    queries: root.queryHistory.slice(0, 50),
                    recentEmojis: root.recentEmojis.slice(0, 18),
                    calcTape: root.calcTape.slice(0, 20),
                    lastAns: root.lastCalcAns
                }))
            } catch (e) {}
        }
    }

    function recordLaunch(key, queryStr) {
        const k = String(key || "").trim()
        if (!k) return
        const next = Object.assign({}, root.frecency)
        const cur = next[k] ? Object.assign({}, next[k]) : { count: 0, lastTs: 0, q: {} }
        cur.count = (Number(cur.count) || 0) + 1
        cur.lastTs = Date.now()
        const ql = String(queryStr || "").trim().toLowerCase()
        if (ql && ql.length <= 24 && !ql.startsWith("pass")) {
            const qm = Object.assign({}, cur.q || {})
            qm[ql] = (Number(qm[ql]) || 0) + 1
            cur.q = qm
        }
        next[k] = cur
        root.frecency = next
        frecencySaveTimer.restart()
    }

    function resetFrecency() {
        root.frecency = ({})
        frecencySaveTimer.restart()
        Notifs.notifySystem("SPOTLIGHT", "LEARNING RESET", "Cleared frecency history.", 1)
    }

    function pushQueryHistory(q) {
        const s = String(q || "").trim()
        if (!s || s.length < 2) return
        if (s.toLowerCase().startsWith("pass") || ClipUtils.isSensitiveText(s)) return
        const next = [s].concat(root.queryHistory.filter(x => x !== s)).slice(0, 50)
        root.queryHistory = next
        root._historyCursor = -1
        historySaveTimer.restart()
    }

    function historyPrev() {
        if (root.queryHistory.length === 0) return ""
        root._historyCursor = Math.min(root.queryHistory.length - 1, root._historyCursor + 1)
        return root.queryHistory[root._historyCursor] || ""
    }

    function historyNext() {
        if (root._historyCursor <= 0) { root._historyCursor = -1; return "" }
        root._historyCursor--
        return root.queryHistory[root._historyCursor] || ""
    }

    function _recordRecentEmoji(e, n) {
        const next = [{ e: String(e), n: String(n || e) }].concat(root.recentEmojis.filter(x => x.e !== e)).slice(0, 18)
        root.recentEmojis = next
        historySaveTimer.restart()
    }

    function _recordCalc(expr, val) {
        root.lastCalcAns = String(val)
        const next = [{ expr: String(expr), value: String(val) }].concat(root.calcTape.filter(x => x.expr !== expr)).slice(0, 20)
        root.calcTape = next
        historySaveTimer.restart()
    }

    function launchIsolated(cmd, hint, workDir) {
        if (!cmd || cmd.length === 0) return false
        const args = [root.launchScript, "--hint", String(hint || "app")]
        if (workDir && String(workDir).length > 0) args.push("--cwd", String(workDir))
        args.push("--")
        for (let i = 0; i < cmd.length; i++) args.push(String(cmd[i]))
        Quickshell.execDetached(args)
        return true
    }

    function launchInTerminal(cmdArgs, keepOpen) {
        const script = keepOpen
            ? "for t in kitty foot alacritty wezterm xterm; do " +
              "  if command -v \"$t\" >/dev/null 2>&1; then " +
              "    case \"$t\" in " +
              "      wezterm) exec \"$t\" start -- sh -c \"$1; printf '\\nPress Enter...'; read _\" ;; " +
              "      *) exec \"$t\" -e sh -c \"$1; printf '\\nPress Enter...'; read _\" ;; " +
              "    esac; " +
              "  fi; " +
              "done"
            : "for t in kitty foot alacritty wezterm xterm; do " +
              "  if command -v \"$t\" >/dev/null 2>&1; then " +
              "    case \"$t\" in " +
              "      wezterm) exec \"$t\" start -- \"$@\" ;; " +
              "      *) exec \"$t\" -e \"$@\" ;; " +
              "    esac; " +
              "  fi; " +
              "done"
        if (keepOpen) {
            const cmdStr = Array.isArray(cmdArgs) ? cmdArgs.map(a => String(a)).join(" ") : String(cmdArgs)
            root.launchIsolated(["sh", "-c", script, "sh", cmdStr], "term", "")
        } else {
            const arr = Array.isArray(cmdArgs) ? cmdArgs : ["sh", "-c", String(cmdArgs)]
            root.launchIsolated(["sh", "-c", script, "sh"].concat(arr), "term", "")
        }
    }

    function launchPkgInfoInTerminal(pkgName) {
        const pkg = String(pkgName || "").trim()
        if (!pkg || !/^[a-zA-Z0-9@._+-]+$/.test(pkg)) return
        const script = "for t in kitty foot alacritty wezterm xterm; do " +
            "  if command -v \"$t\" >/dev/null 2>&1; then " +
            "    case \"$t\" in " +
            "      wezterm) exec \"$t\" start -- sh -c 'pacman -Qi -- \"$1\"; printf \"\\nPress Enter...\"; read _' sh \"$1\" ;; " +
            "      *) exec \"$t\" -e sh -c 'pacman -Qi -- \"$1\"; printf \"\\nPress Enter...\"; read _' sh \"$1\" ;; " +
            "    esac; " +
            "  fi; " +
            "done"
        root.launchIsolated(["sh", "-c", script, "sh", pkg], "term", "")
    }

    // ---- On-demand Providers (fd files, pacman pkgs, taskmgr-probe kill, ssh, systemd) ----
    Timer {
        id: fdDebounce
        interval: 120
        onTriggered: {
            const q = root._pendingFileQuery
            if (!q) { root.fileResults = []; return }
            if (fdProc.running) fdProc.running = false
            root.fileBusy = true
            const home = Quickshell.env("HOME") || "."
            const isAbs = q.startsWith("/") || q.startsWith("~/")
            if (isAbs) {
                const exp = q.startsWith("~/") ? (home + q.slice(1)) : q
                const slash = exp.lastIndexOf("/")
                const dir = slash > 0 ? exp.slice(0, slash) : "/"
                const pat = exp.slice(slash + 1)
                fdProc.command = ["sh", "-c", "command -v fd >/dev/null 2>&1 && fd --max-depth 2 --max-results 40 -i -- \"$1\" \"$2\" || find \"$2\" -maxdepth 2 -iname \"*$1*\" 2>/dev/null | head -n 40", "sh", pat, dir]
            } else {
                fdProc.command = ["sh", "-c", "command -v fd >/dev/null 2>&1 && fd --max-results 40 -i -- \"$1\" \"$2\" || find \"$2\" -maxdepth 4 -iname \"*$1*\" 2>/dev/null | head -n 40", "sh", q, home]
            }
            fdProc.running = true
        }
    }

    Process {
        id: fdProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.fileBusy = false
                const home = Quickshell.env("HOME") || ""
                const lines = (this.text || "").split("\n").map(s => s.trim()).filter(s => s.length > 0).slice(0, 40)
                root.fileResults = lines.map(p => ({
                    kind: "file",
                    path: p,
                    name: p.split("/").pop() || p,
                    sub: (home && p.startsWith(home)) ? ("~" + p.slice(home.length)) : p
                }))
                root.dataVersion++
            }
        }
    }

    function requestFileSearch(q) {
        const s = String(q || "").trim()
        if (s === root._pendingFileQuery) return
        root._pendingFileQuery = s
        if (!s) { root.fileResults = []; return }
        fdDebounce.restart()
    }

    Timer {
        id: pkgDebounce
        interval: 180
        onTriggered: {
            const q = root._pendingPkgQuery
            if (!q || q.length < 2) { root.pkgResults = []; return }
            if (pkgProc.running) pkgProc.running = false
            root.pkgBusy = true
            pkgProc.command = ["sh", "-c", "command -v pacman >/dev/null 2>&1 && pacman -Qs -- \"$1\" 2>/dev/null | head -n 80 || true", "sh", q]
            pkgProc.running = true
        }
    }

    Process {
        id: pkgProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.pkgBusy = false
                const lines = (this.text || "").split("\n")
                const out = []
                for (let i = 0; i < lines.length && out.length < 40; i++) {
                    const l = lines[i]
                    if (l && !l.startsWith(" ")) {
                        const sp = l.indexOf(" ")
                        const full = sp > 0 ? l.slice(0, sp) : l
                        const nm = full.split("/").pop()
                        const ver = sp > 0 ? l.slice(sp + 1).trim() : ""
                        const desc = (i + 1 < lines.length && lines[i + 1].startsWith(" ")) ? lines[i + 1].trim() : ""
                        out.push({ kind: "pkg", pkgName: nm, name: nm + (ver ? ("  " + ver) : ""), sub: desc || full })
                    }
                }
                root.pkgResults = out
                root.dataVersion++
            }
        }
    }

    function requestPkgSearch(q) {
        const s = String(q || "").trim()
        if (s === root._pendingPkgQuery) return
        root._pendingPkgQuery = s
        if (s.length < 2) { root.pkgResults = []; return }
        pkgDebounce.restart()
    }

    Process {
        id: killProc
        command: [root.probeBin]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse((this.text || "{}").trim())
                    const procs = Array.isArray(d.processes) ? d.processes.slice() : []
                    procs.sort((a, b) => (Number(b.memMb) || 0) - (Number(a.memMb) || 0))
                    root.killResults = procs.slice(0, 40).map(p => ({
                        kind: "kill",
                        pid: Number(p.pid) || 0,
                        procName: String(p.name || ""),
                        memMb: Number(p.memMb) || 0,
                        user: String(p.user || ""),
                        status: String(p.status || ""),
                        name: String(p.name || "") + "  (PID " + p.pid + ")",
                        sub: (Number(p.memMb) || 0).toFixed(1) + " MB  ·  " + String(p.status || "?") + "  ·  " + String(p.user || "?") + "  ·  Enter SIGTERM / Shift+Enter SIGKILL"
                    }))
                    root.dataVersion++
                } catch (e) {}
            }
        }
    }

    function refreshKillList() {
        root._lastKillRefreshMs = Date.now()
        if (!killProc.running) killProc.running = true
    }

    Process {
        id: svcProc
        command: ["sh", "-c", "systemctl --user list-units --type=service --all --no-legend --no-pager 2>/dev/null | head -n 50"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = (this.text || "").split("\n").map(s => s.trim()).filter(s => s.length > 0)
                root.svcResults = lines.map(l => {
                    const parts = l.split(/\s+/)
                    const unit = parts[0] || ""
                    const active = parts[2] || ""
                    const desc = parts.slice(4).join(" ")
                    return { kind: "svc", unit: unit, activeState: active, name: unit, sub: active.toUpperCase() + (desc ? (" · " + desc) : "") }
                })
                root.dataVersion++
            }
        }
    }

    function refreshSvcList() {
        root._lastSvcRefreshMs = Date.now()
        if (!svcProc.running) svcProc.running = true
    }

    Process {
        id: sshProc
        command: ["sh", "-c", "grep -i '^Host ' \"$HOME/.ssh/config\" 2>/dev/null | awk '{for(i=2;i<=NF;i++) if($i!~\"[*?]\") print $i}' | sort -u"]
        stdout: StdioCollector {
            onStreamFinished: {
                root._sshLoaded = true
                root.sshHosts = (this.text || "").split("\n").map(s => s.trim()).filter(s => s.length > 0)
                root.dataVersion++
            }
        }
    }

    function ensureSshLoaded() {
        if (!root._sshLoaded && !sshProc.running) sshProc.running = true
    }

    // ---- Commands Catalog (plus dynamic live toggles, themes, skins, notes, alarms!) ----
    readonly property var cmdList: [
        { id: "settings",    name: "Settings",              sub: "Theme, Bar, Depth Wallpaper & Alerts", icon: "gear",   act: () => ShellState.openSettings("home") },
        { id: "plugins",     name: "UI Plugins & Skins",    sub: "Swap shell skin, colors & widgets",    icon: "star",   act: () => ShellState.openSettings("desktop_bar") },
        { id: "wallpapers",  name: "Wallpaper Picker",      sub: "Animated wallpaper & mood selector",   icon: "moon",   act: () => { ShellState.closePanel(); ShellState.toggleWallpaperPicker() } },
        { id: "themes",      name: "Theme Picker",          sub: "Animated color theme selector",        icon: "star",   act: () => { ShellState.closePanel(); ShellState.toggleThemePicker() } },
        { id: "depth",       name: "Edit Desktop Widgets",  sub: "Open Depth Wallpaper Edit Mode",       icon: "moon",   act: () => { if (!Depth.enabled) Depth.toggle(); ShellState.closePanel(); Depth.enterEditMode() } },
        { id: "taskmgr",     name: "Task Manager",          sub: "Processes, Performance & Services",    icon: "control",act: () => { ShellState.closePanel(); TaskMgr.openWindow() } },
        { id: "cc",          name: "Control Center",        sub: "Wi-Fi, Bluetooth, Audio & Capture",    icon: "control",act: () => ShellState.openPanel("controlCenter") },
        { id: "favs",        name: "Favorites Vault",       sub: "Pinned & password-locked clipboard",   icon: "lock",   act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = "fav " } },
        { id: "clipboard",   name: "Clipboard Studio",      sub: "Two-pane history, diffs & inspector",  icon: "clipboard", act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = "clip " } },
        { id: "pastenext",   name: "Paste Next from Stack", sub: "Pop next queued clipboard item",       icon: "ring",   act: () => { ShellState.closePanel(); Clipboard.pasteNext() } },
        { id: "emoji",       name: "Emoji Picker",          sub: "Visual grid of 1,934 emojis",          icon: "star",   act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = ":" } },
        { id: "kaomoji",     name: "Kaomoji Picker",        sub: "Visual grid of 1,582 kaomojis",        icon: "star",   act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = "kao " } },
        { id: "snippets",    name: "Snippets",              sub: "Expand text templates",                icon: "clipboard", act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = "s " } },
        { id: "wifi",        name: "Toggle Wi-Fi",          sub: "Switch Wi-Fi radio on/off",            icon: "wifi",   toggleState: () => Network.wifiEnabled, act: () => Network.toggleWifi() },
        { id: "wifinetworks",name: "Wi-Fi Networks",        sub: "Quick-connect Wi-Fi (>wifi)",          icon: "wifi",   act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = ">wifi " } },
        { id: "bt",          name: "Toggle Bluetooth",      sub: "Switch Bluetooth power on/off",        icon: "bluetooth", toggleState: () => Network.btEnabled, act: () => Network.toggleBt() },
        { id: "btdevices",   name: "Bluetooth Devices",     sub: "Connect/disconnect BT (>bt)",          icon: "bluetooth", act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = ">bt " } },
        { id: "windows",     name: "Jump to Window",        sub: "Switch open windows (>win)",           icon: "control", act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = ">win " } },
        { id: "dnd",         name: "Toggle Do Not Disturb", sub: "Silence desktop notifications",        icon: "bell",   toggleState: () => Notifs.dnd, act: () => Notifs.toggleDnd() },
        { id: "night",       name: "Toggle Night Light",    sub: "Blue-light screen warmth filter",      icon: "moon",   toggleState: () => Network.nightLightOn, act: () => Network.toggleNightLight() },
        { id: "caffeine",    name: "Toggle Keep Awake",     sub: "Prevent idle & sleep (Caffeine)",      icon: "sun",    toggleState: () => Power.caffeineActive, act: () => Power.toggleCaffeine() },
        { id: "mic",         name: "Toggle Mic Mute",       sub: "Mute or unmute microphone input",      icon: "muted",  toggleState: () => Audio.micMuted, act: () => Audio.toggleMicMute() },
        { id: "boost",       name: "Toggle 150% Boost",     sub: "Allow output volume above 100%",       icon: "speaker",toggleState: () => Audio.boostEnabled, act: () => Audio.setBoostEnabled(!Audio.boostEnabled) },
        { id: "ossync",      name: "Toggle OS Theme Sync",  sub: "Sync theme across GTK/Qt/Terminals",   icon: "gear",   toggleState: () => ThemeEngine.enabled, act: () => { ThemeEngine.setProp("enabled", !ThemeEngine.enabled, false); if (ThemeEngine.enabled) ThemeEngine.applyNow(true) } },
        { id: "lock",        name: "Lock Screen",           sub: "Lock desktop immediately",             icon: "lock",   act: () => ShellState.lockScreen() },
        { id: "power",       name: "Power Menu",            sub: "Open shutdown / reboot / sleep menu",  icon: "power",  act: () => ShellState.openPanel("power") },
        { id: "reboot",      name: "Reboot",                sub: "Restart the computer",                 icon: "reboot", act: () => { ShellState.closePanel(); ShellState.runPowerAction("reboot", "REBOOT") } },
        { id: "suspend",     name: "Suspend / Sleep",       sub: "Put device to sleep",                  icon: "moon",   act: () => { ShellState.closePanel(); ShellState.runPowerAction("suspend", "SUSPEND") } },
        { id: "logout",      name: "Logout",                sub: "Exit compositor session",              icon: "logout", act: () => { ShellState.closePanel(); ShellState.exitSession() } },
        { id: "hub",         name: "Main Menu Hub",         sub: "Open Hub dashboard",                   icon: "star",   act: () => ShellState.openDashboardTab("home") },
        { id: "media",       name: "Sound Test / Media",    sub: "Open music player & real cava",        icon: "note",   act: () => ShellState.openDashboardTab("media") },
        { id: "notes",       name: "Notes",                 sub: "Persistent notes with timers",         icon: "note",   act: () => ShellState.openDashboardTab("notes") },
        { id: "calendar",    name: "Calendar",              sub: "Open monthly calendar view",           icon: "star",   act: () => ShellState.openDashboardTab("calendar") },
        { id: "pomodoro",    name: "Pomodoro Timer",        sub: "Focus & break countdown timer",        icon: "bell",   act: () => ShellState.openDashboardTab("pomodoro") },
        { id: "clocks",      name: "Clocks & Alarms",       sub: "Custom clock, alarms & stopwatch",     icon: "bell",   act: () => ShellState.openDashboardTab("clock") },
        { id: "alerts",      name: "Notification Center",   sub: "View saved alerts history",            icon: "bell",   act: () => ShellState.openPanel("notifications") },
        { id: "clearclip",   name: "Clear Clipboard",       sub: "Clears non-favorite clipboard items",  icon: "ring",   act: () => { Clipboard.clearAll(); Notifs.notifySystem("CLIPBOARD", "CLEANED", "Favorites & locked items kept safe.", 1); ShellState.closePanel() } },
        { id: "clearnotifs", name: "Clear Notifications",   sub: "Delete all saved notifications",       icon: "bell",   act: () => { Notifs.clearHistory(); ShellState.closePanel() } },
        { id: "resetlearn",  name: "Reset Launcher Learning", sub: "Wipe frecency ranking history",      icon: "reboot", act: () => { root.resetFrecency(); ShellState.closePanel() } },
        { id: "shotregion",  name: "Screenshot Region",     sub: "Select area (PNG -> clipboard & file)",icon: "star",   act: () => { ShellState.closePanel(); Screenshot.captureDelayed("region", 380) } },
        { id: "shotscreen",  name: "Screenshot Screen",     sub: "Full screen (PNG -> clipboard & file)",icon: "star",   act: () => { ShellState.closePanel(); Screenshot.captureDelayed("screen", 380) } },
        { id: "shotwindow",  name: "Screenshot Window",     sub: "Active window (PNG -> clipboard)",     icon: "star",   act: () => { ShellState.closePanel(); Screenshot.captureDelayed("window", 380) } },
        { id: "rectoggle",   name: "Toggle Screen Record",  sub: "Start / stop recording",               icon: "ring",   act: () => { ShellState.closePanel(); Screenshot.toggleRecording() } }
    ]

    function prepareList(arr) {
        if (!Array.isArray(arr)) return []
        for (let i = 0; i < arr.length; i++) {
            const it = arr[i]
            it._t = Fuzzy.tokenize(String(it.n || "") + " " + String(it.k || ""))
        }
        return arr
    }

    function ensureEmojisLoaded() {
        if (!root._emojisLoaded) root._emojisLoaded = true
        emojiEvictTimer.restart()
    }
    function ensureKaomojisLoaded() {
        if (!root._kaomojisLoaded) root._kaomojisLoaded = true
        emojiEvictTimer.restart()
    }

    // Evict 3,516 parsed emoji/kaomoji rows after 5m idle while Launcher is closed
    Timer {
        id: emojiEvictTimer
        interval: 300000
        onTriggered: {
            if (ShellState.panel === "launcher") {
                emojiEvictTimer.restart()
                return
            }
            if (root._emojisLoaded || root.allEmojis.length > 0) {
                root.allEmojis = []
                root._emojisLoaded = false
                root.emojisReady = false
            }
            if (root._kaomojisLoaded || root.allKaomojis.length > 0) {
                root.allKaomojis = []
                root._kaomojisLoaded = false
                root.kaomojisReady = false
            }
        }
    }

    FileView {
        id: emojiFile
        path: root._emojisLoaded ? Qt.resolvedUrl("../data/emojis.json").toString().replace(/^file:\/\//, "") : ""
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(emojiFile.text())
                if (Array.isArray(parsed)) {
                    root.allEmojis = root.prepareList(parsed)
                    root.emojisReady = true
                    root.dataVersion++
                }
            } catch (e) {}
        }
    }

    FileView {
        id: kaomojiFile
        path: root._kaomojisLoaded ? Qt.resolvedUrl("../data/kaomojis.json").toString().replace(/^file:\/\//, "") : ""
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(kaomojiFile.text())
                if (Array.isArray(parsed)) {
                    root.allKaomojis = root.prepareList(parsed)
                    root.kaomojisReady = true
                    root.dataVersion++
                }
            } catch (e) {}
        }
    }

    function rebuildAppIndex() {
        const src = root.apps || []
        const out = []
        for (let i = 0; i < src.length; i++) {
            const a = src[i]
            if (!a || a.noDisplay) continue
            const nm = String(a.name || a.id || "")
            const cm = String(a.comment || "")
            const kw = a.keywords ? a.keywords.join(" ") : ""
            const nameLower = nm.toLowerCase()
            const fullHay = (nameLower + " " + cm + " " + kw).toLowerCase()
            out.push({
                entry: a,
                id: String(a.id || nm),
                name: nm,
                sub: cm,
                icon: a.icon,
                nameLower: nameLower,
                nameTokens: Fuzzy.tokenize(nameLower),
                fullHay: fullHay,
                fullTokens: Fuzzy.tokenize(fullHay)
            })
        }
        root._appIndex = out
        root.dataVersion++
    }

    function _prepareCmdIndex() {
        for (let i = 0; i < root.cmdList.length; i++) {
            const c = root.cmdList[i]
            c._shortHay = (c.name + " " + c.id).toLowerCase()
            c._shortT = Fuzzy.tokenize(c._shortHay)
            c._hay = (c._shortHay + " " + c.sub).toLowerCase()
            c._t = Fuzzy.tokenize(c._hay)
        }
    }

    onAppsChanged: rebuildAppIndex()
    Component.onCompleted: {
        _prepareCmdIndex()
        rebuildAppIndex()
    }

    function headerFor(mode) {
        if (mode === "windows") return "WINDOWS"
        if (mode === "files") return "FILES"
        if (mode === "emoji") return "EMOJI"
        if (mode === "kaomoji") return "KAOMOJI"
        if (mode === "fav") return "VAULT"
        if (mode === "clipboard") return "CLIPBOARD"
        if (mode === "snippets") return "SNIPPETS"
        if (mode === "calc") return "CALCULATOR"
        if (mode === "cmd") return "COMMANDS"
        if (mode === "web") return "WEB SEARCH"
        return "SPOTLIGHT"
    }

    function buildClipRow(r) {
        const unlocked = !r.locked || Clipboard.isUnlocked(r.id)
        const isImg = !!r.isImage
        const txt = r.locked
            ? (unlocked ? (Clipboard.unlockedText(r.id) || String(r.text || "")) : "")
            : String(r.text || "")
        const cType = isImg ? "image" : (r.locked && !unlocked ? "text" : String(r.clipType || ClipUtils.detectType(txt)))
        const colorInfo = (!isImg && unlocked && cType === "color") ? ClipUtils.parseColor(txt) : null
        const tagsCsv = String(r.tagsCsv || "")
        return {
            kind: "clip",
            id: r.id,
            text: txt,
            stamp: r.stamp,
            timestamp: Number(r.timestamp) || 0,
            copyCount: Number(r.copyCount) || 1,
            isUrl: !!r.isUrl && !isImg,
            isImage: isImg,
            clipType: cType,
            codeLang: unlocked ? String(r.codeLang || "") : "",
            sensitive: unlocked ? !!r.sensitive : false,
            domain: unlocked ? (isImg ? (r.imgFormat || "IMAGE") : String(r.domain || "")) : "LOCKED",
            previewPath: unlocked ? String(r.previewPath || "") : "",
            linkPreviewPath: unlocked ? String(r.linkPreviewPath || "") : "",
            linkTitle: unlocked ? String(r.linkTitle || "") : "",
            linkSite: unlocked ? String(r.linkSite || "") : "",
            darkIcon: unlocked ? !!r.darkIcon : false,
            imgHash: String(r.imgHash || ""),
            imagePath: isImg ? String(r.imagePath || "") : "",
            thumbPath: isImg ? String(r.thumbPath || r.imagePath || "") : "",
            imgWidth: Number(r.imgWidth) || 0,
            imgHeight: Number(r.imgHeight) || 0,
            imgBytes: Number(r.imgBytes) || 0,
            imgFormat: String(r.imgFormat || ""),
            dominantColor: String(r.dominantColor || ""),
            ocrText: isImg ? String(r.ocrText || "") : "",
            colorInfo: colorInfo,
            favorite: !!r.favorite,
            locked: !!r.locked,
            unlocked: unlocked,
            tagsCsv: tagsCsv,
            stackPos: Clipboard.stackPosition(r.id)
        }
    }

    function _clipMatchesFilter(row, filterId) {
        if (!filterId || filterId === "all") return true
        if (filterId.startsWith("tag:")) {
            const want = filterId.slice(4).trim().toLowerCase()
            if (!want) return true
            return String(row.tagsCsv || "").toLowerCase().split(",").indexOf(want) >= 0
        }
        if (filterId === "img" || filterId === "image" || filterId === "images") return row.isImage
        if (filterId === "link" || filterId === "links" || filterId === "url" || filterId === "urls") return row.isUrl
        if (filterId === "color" || filterId === "colors") return row.clipType === "color"
        if (filterId === "code") return row.clipType === "code" || row.clipType === "json"
        if (filterId === "jwt") return row.clipType === "jwt"
        if (filterId === "epoch") return row.clipType === "epoch"
        if (filterId === "fav" || filterId === "favs" || filterId === "vault") return row.favorite || row.locked
        if (filterId === "text") return !row.isImage && !row.isUrl && row.clipType !== "color" && row.clipType !== "code" && row.clipType !== "json"
        if (filterId === "secret" || filterId === "secrets") return row.locked || row.sensitive
        return true
    }

    function _queryClipboardInternal(rawTerm, explicitFilter, favOnly) {
        let term = String(rawTerm || "").trim()
        let filterId = explicitFilter || (favOnly ? "fav" : "all")
        const tagMatch = term.match(/^#tag:([a-z0-9_-]+)\s*/i)
        if (tagMatch) {
            filterId = "tag:" + tagMatch[1].toLowerCase()
            term = term.slice(tagMatch[0].length).trim()
        } else {
            const filterMatch = term.match(/^#(img|images?|links?|urls?|colors?|code|jwt|epoch|favs?|vault|text|secrets?)\b\s*/i)
            if (filterMatch) {
                filterId = filterMatch[1].toLowerCase()
                term = term.slice(filterMatch[0].length).trim()
            }
        }
        const terms = term.length > 0 ? term.toLowerCase().split(/\s+/) : []
        const favs = []
        const rest = []
        for (let i = 0; i < Clipboard.model.count; i++) {
            const r = Clipboard.model.get(i)
            if (favOnly && !r.favorite && !r.locked) continue
            const row = root.buildClipRow(r)
            if (!root._clipMatchesFilter(row, filterId)) continue
            if (terms.length > 0) {
                if (!row.unlocked) continue
                const hay = (
                    String(row.domain) + " " +
                    String(row.linkTitle) + " " +
                    String(row.linkSite) + " " +
                    String(row.codeLang) + " " +
                    String(row.clipType) + " " +
                    String(row.ocrText) + " " +
                    String(row.tagsCsv) + " " +
                    String(row.text)
                ).toLowerCase()
                if (Fuzzy.scoreAll(terms, hay, null) <= 0) continue
            }
            if (r.favorite || r.locked) favs.push(row)
            else rest.push(row)
        }
        return favs.concat(rest)
    }

    function queryClipboard(rawTerm, filterId) {
        return root._queryClipboardInternal(rawTerm, filterId || "all", false)
    }

    function iconSource(name) {
        if (!name) return ""
        if (name.indexOf("/") === 0) return PluginManager.fileUrl(name)
        if (name.indexOf("file:") === 0 || name.indexOf("image:") === 0) return name
        return Quickshell.iconPath(name, "application-x-executable")
    }

    function evalMath(raw) { return MathUtil.evalMath(raw) }
    function looksLikeMath(s) { return MathUtil.looksLikeMath(s) }

    function _makePassword(len) {
        const n = Math.max(8, Math.min(64, Math.round(Number(len) || 20)))
        const chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789!@#$%^&*-_=+"
        const limit = Math.floor(256 / chars.length) * chars.length
        let out = ""
        let pool = Clipboard.consumeEntropyHex(Math.max(48, n * 2))
        let pos = 0
        let mixCounter = 0
        while (out.length < n) {
            if (pos + 1 >= pool.length) {
                pool += Crypto.sha256(Date.now() + ":" + (mixCounter++) + ":" + Math.random() + ":" + out.length)
            }
            const b = parseInt(pool.slice(pos, pos + 2), 16)
            pos += 2
            if (!isNaN(b) && b < limit) out += chars[b % chars.length]
        }
        return out
    }

    function _inlineGenerator(q, ql) {
        if (ql === "uuid") {
            const u = Snippets.makeUuid(Clipboard._entropyPool)
            return { kind: "calc", value: u, name: u, sub: "UUID v4 · Enter to copy", copyText: u }
        }
        const pm = ql.match(/^pass(?:\s+(\d{1,2}))?$/)
        if (pm) {
            const p = root._makePassword(pm[1] ? parseInt(pm[1], 10) : 20)
            return { kind: "calc", isSecretGen: true, value: p, name: "•••••••• (" + p.length + " chars)", sub: "Generated password · Copies transiently (never saved!)", copyText: p }
        }
        if (ql === "ip") {
            const ip = Network.ipAddress || "Offline"
            return { kind: "calc", value: ip, name: ip, sub: "Local active IPv4 · Enter to copy", copyText: Network.ipAddress || "" }
        }
        if (ql.startsWith("hash sha256 ")) {
            const txt = q.slice(12)
            const h = Crypto.sha256(txt)
            return { kind: "calc", value: h, name: h.slice(0, 32) + "...", sub: "SHA-256 · Enter to copy full hex", copyText: h }
        }
        if (ql.startsWith("b64 ")) {
            const enc = ClipUtils.transformText("b64_encode", q.slice(4))
            return enc ? { kind: "calc", value: enc, name: enc, sub: "Base64 encode · Enter to copy", copyText: enc } : null
        }
        if (ql.startsWith("unb64 ")) {
            const dec = ClipUtils.transformText("b64_decode", q.slice(6))
            return dec !== null ? { kind: "calc", value: dec, name: dec, sub: "Base64 decode · Enter to copy", copyText: dec } : null
        }
        if (ql.startsWith("url ")) {
            const enc = ClipUtils.transformText("url_encode", q.slice(4))
            return enc ? { kind: "calc", value: enc, name: enc, sub: "URL encode · Enter to copy", copyText: enc } : null
        }
        if (ql === "epoch") {
            const ep = String(Math.floor(Date.now() / 1000))
            return { kind: "calc", value: ep, name: ep, sub: "Current Unix epoch (seconds)", copyText: ep }
        }
        const epInfo = ClipUtils.parseEpoch(q)
        if (epInfo) {
            return { kind: "calc", value: epInfo.iso, name: epInfo.iso, sub: epInfo.local + " · " + epInfo.relative, copyText: epInfo.iso }
        }
        const colInfo = ClipUtils.parseColor(q)
        if (colInfo) {
            const wb = ClipUtils.wcagBadges(colInfo)
            return { kind: "calc", colorHex: colInfo.hex, value: colInfo.hex, name: colInfo.hex + "  " + colInfo.rgb, sub: colInfo.hsl + " · Best WCAG: " + (wb ? wb.bestTag : ""), copyText: colInfo.hex }
        }
        const lm = ql.match(/^lorem(?:\s+(\d{1,3}))?$/)
        if (lm) {
            const words = ["lorem","ipsum","dolor","sit","amet","consectetur","adipiscing","elit","sed","do","eiusmod","tempor","incididunt","ut","labore","et","dolore","magna","aliqua","enim","ad","minim","veniam"]
            const cnt = Math.max(1, Math.min(120, lm[1] ? parseInt(lm[1], 10) : 16))
            const arr = []
            for (let i = 0; i < cnt; i++) arr.push(words[i % words.length])
            const txt = arr.join(" ")
            return { kind: "calc", value: txt, name: txt.slice(0, 56) + (txt.length > 56 ? "..." : ""), sub: cnt + " words placeholder text", copyText: txt }
        }
        return null
    }

    function _openWindowsList(term) {
        const tls = Compositor.toplevels || []
        const tl = String(term || "").trim().toLowerCase()
        const out = []
        for (let i = 0; i < tls.length; i++) {
            const w = tls[i]
            if (!w) continue
            const title = String(w.title || "")
            const appId = String(w.appId || (w.lastIpcObject && w.lastIpcObject.class) || "")
            const ws = Number((w.lastIpcObject && w.lastIpcObject.workspace && w.lastIpcObject.workspace.id) || (w.workspace && w.workspace.id) || 0)
            const hay = (title + " " + appId).toLowerCase()
            if (tl && Fuzzy.scoreAll(tl.split(/\s+/), hay, null) <= 0) continue
            out.push({
                kind: "window",
                toplevel: w,
                appId: appId,
                workspaceId: ws,
                name: title || appId || "Window",
                sub: (appId ? appId + " · " : "") + (ws > 0 ? ("WS " + ws) : "Running"),
                icon: Workspaces.lookupIconForClass(appId)
            })
        }
        return out
    }

    // Unified query evaluator: returns { mode, headerLabel, results }
    function query(raw) {
        const q = String(raw || "").trim()
        const ql = q.toLowerCase()

        // 1) @ WINDOWS
        if (q.startsWith("@")) {
            return { mode: "windows", headerLabel: "WINDOWS", results: root._openWindowsList(q.slice(1)) }
        }

        // 2) FILES (f , ~/, /)
        if (ql.startsWith("f ") || q.startsWith("~/") || (q.startsWith("/") && !q.startsWith("//"))) {
            const term = ql.startsWith("f ") ? q.slice(2).trim() : q
            root.requestFileSearch(term)
            return { mode: "files", headerLabel: "FILES", results: root.fileResults }
        }

        // 3) WEB BANGS (!g, !gh, !yt, !arch, !w, !ddg, ?)
        if (q.startsWith("?")) {
            const wt = q.slice(1).trim()
            const b = root.webBangs[Config.spotlightDefaultBang] || root.webBangs.g
            return {
                mode: "web",
                headerLabel: "WEB SEARCH",
                results: wt ? [{ kind: "web", bang: Config.spotlightDefaultBang, url: b.url + encodeURIComponent(wt), name: "Search " + b.name + ": " + wt, sub: b.url + "..." }] : []
            }
        }
        const bm = q.match(/^!([a-z]+)\s+(.+)$/i)
        if (bm) {
            const bk = bm[1].toLowerCase()
            const b = root.webBangs[bk]
            if (b) {
                return {
                    mode: "web",
                    headerLabel: b.name.toUpperCase(),
                    results: [{ kind: "web", bang: bk, url: b.url + encodeURIComponent(bm[2].trim()), name: b.name + ": " + bm[2].trim(), sub: "Opens detached browser · Enter" }]
                }
            }
        }

        // 4) SNIPPETS (s , ;)
        if (ql === "s" || ql.startsWith("s ") || q.startsWith(";")) {
            const term = q.startsWith(";") ? q.slice(1).trim().toLowerCase() : q.slice(1).trim().toLowerCase()
            const out = []
            const src = Clipboard.snippets || []
            for (let i = 0; i < src.length; i++) {
                const sn = src[i]
                if (term && (sn.trigger + " " + sn.title + " " + sn.body).toLowerCase().indexOf(term) < 0) continue
                out.push({ kind: "snippet", snippet: sn, name: ";" + sn.trigger + "  " + sn.title, sub: sn.body })
            }
            return { mode: "snippets", headerLabel: "SNIPPETS", results: out }
        }

        // 5) DEEP LOCAL PROVIDERS (n , al , nf , ssh , kill , pkg , svc , $)
        if (ql.startsWith("n ")) {
            const nt = q.slice(2).trim().toLowerCase()
            const out = []
            for (let i = 0; i < Notes.model.count; i++) {
                const nr = Notes.model.get(i)
                if (nt && (String(nr.title) + " " + String(nr.body)).toLowerCase().indexOf(nt) < 0) continue
                out.push({ kind: "note", id: nr.id, name: nr.title || "Note", sub: String(nr.body || "").split("\n")[0] || "Empty note", body: String(nr.body || "") })
            }
            return { mode: "cmd", headerLabel: "NOTES", results: out }
        }
        if (ql === "al" || ql.startsWith("al ")) {
            const at = q.slice(2).trim().toLowerCase()
            const out = []
            for (let i = 0; i < Alarms.model.count; i++) {
                const ar = Alarms.model.get(i)
                const lbl = Alarms.pad2(ar.hour) + ":" + Alarms.pad2(ar.minute) + "  " + (ar.label || "Alarm")
                if (at && lbl.toLowerCase().indexOf(at) < 0) continue
                out.push({ kind: "alarm", id: ar.id, enabled: !!ar.enabled, name: lbl, sub: ar.enabled ? "Enabled · Enter toggles" : "Disabled · Enter toggles" })
            }
            return { mode: "cmd", headerLabel: "ALARMS", results: out }
        }
        if (ql === "nf" || ql.startsWith("nf ")) {
            const nft = q.slice(2).trim().toLowerCase()
            const out = []
            for (let i = 0; i < Notifs.historyModel.count && out.length < 40; i++) {
                const r = Notifs.historyModel.get(i)
                const hay = (String(r.appName) + " " + String(r.summary) + " " + String(r.body)).toLowerCase()
                if (nft && hay.indexOf(nft) < 0) continue
                out.push({ kind: "calc", value: String(r.summary || "") + (r.body ? ("\n" + r.body) : ""), name: String(r.summary || r.appName), sub: String(r.appName) + " · " + String(r.timestamp), copyText: String(r.summary || "") + (r.body ? ("\n" + r.body) : "") })
            }
            return { mode: "cmd", headerLabel: "ALERTS", results: out }
        }
        if (ql === "ssh" || ql.startsWith("ssh ")) {
            root.ensureSshLoaded()
            const st = q.slice(3).trim().toLowerCase()
            const out = root.sshHosts.filter(h => !st || h.toLowerCase().indexOf(st) >= 0).map(h => ({
                kind: "ssh", host: h, name: "ssh " + h, sub: "Open SSH session in detached terminal"
            }))
            return { mode: "cmd", headerLabel: "SSH", results: out }
        }
        if (ql === "kill" || ql.startsWith("kill ")) {
            if (root.killResults.length === 0 || (Date.now() - root._lastKillRefreshMs) > 2500) root.refreshKillList()
            const kt = q.slice(4).trim().toLowerCase()
            return { mode: "cmd", headerLabel: "KILL", results: root.killResults.filter(p => !kt || p.name.toLowerCase().indexOf(kt) >= 0) }
        }
        if (ql.startsWith("pkg ")) {
            root.requestPkgSearch(q.slice(4).trim())
            return { mode: "cmd", headerLabel: "PACKAGES", results: root.pkgResults }
        }
        if (ql === "svc" || ql.startsWith("svc ")) {
            if (root.svcResults.length === 0 || (Date.now() - root._lastSvcRefreshMs) > 2500) root.refreshSvcList()
            const vt = q.slice(3).trim().toLowerCase()
            return { mode: "cmd", headerLabel: "SERVICES", results: root.svcResults.filter(u => !vt || u.unit.toLowerCase().indexOf(vt) >= 0) }
        }
        if (q.startsWith("$ ") && q.length > 2) {
            const shCmd = q.slice(2).trim()
            return { mode: "cmd", headerLabel: "RUN", results: [{ kind: "shell", shellCmd: shCmd, name: "$ " + shCmd, sub: "Run in detached terminal (Shift+Enter keeps open)" }] }
        }

        // 6) EMOJI MODE
        if (q.startsWith(":") || ql === "emoji" || ql.startsWith("emoji ")) {
            root.ensureEmojisLoaded()
            root.ensureKaomojisLoaded()
            const term = q.startsWith(":") ? q.slice(1).trim().toLowerCase() : q.slice(5).trim().toLowerCase()
            const terms = term.length > 0 ? term.split(/\s+/) : []
            const scored = []
            const eSrc = root.allEmojis
            const kSrc = root.allKaomojis
            const limit = Math.max(120, Config.spotlightEmojiResultLimit)
            if (terms.length === 0) {
                for (let r = 0; r < root.recentEmojis.length; r++) {
                    const re = root.recentEmojis[r]
                    scored.push({ s: 200, row: { kind: "emoji", emoji: re.e, name: re.n, sub: "Recent", recent: true } })
                }
                for (let i = 0; i < eSrc.length && scored.length < 160; i++) {
                    const it = eSrc[i]
                    scored.push({ s: 100, row: { kind: "emoji", emoji: it.e, name: it.n, sub: it.k } })
                }
                for (let j = 0; j < kSrc.length && scored.length < limit + 60; j++) {
                    const kt = kSrc[j]
                    scored.push({ s: 90, row: { kind: "kaomoji", kaomoji: kt.e, name: kt.e, sub: kt.k } })
                }
            } else {
                for (let i = 0; i < eSrc.length; i++) {
                    const it = eSrc[i]
                    const s = (terms.length === 1 && it.e === terms[0]) ? 200 : Fuzzy.scoreAll(terms, it.k, it._t)
                    if (s > 0) scored.push({ s: s + 4, row: { kind: "emoji", emoji: it.e, name: it.n, sub: it.k } })
                }
                for (let j = 0; j < kSrc.length; j++) {
                    const kt = kSrc[j]
                    const s = (terms.length === 1 && kt.e.indexOf(terms[0]) >= 0) ? 180 : Fuzzy.scoreAll(terms, kt.k, kt._t)
                    if (s > 0) scored.push({ s: s, row: { kind: "kaomoji", kaomoji: kt.e, name: kt.e, sub: kt.k } })
                }
                scored.sort((a, b) => b.s - a.s)
            }
            const out = []
            for (let m = 0; m < scored.length && m < limit; m++) out.push(scored[m].row)
            return { mode: "emoji", headerLabel: "EMOJI", results: out }
        }

        // 7) KAOMOJI MODE
        if (q.startsWith("k:") || ql === "kao" || ql.startsWith("kao ") || ql === "kaomoji" || ql.startsWith("kaomoji ")) {
            root.ensureKaomojisLoaded()
            const term = q.startsWith("k:") ? q.slice(2).trim().toLowerCase() : q.replace(/^(kaomoji|kao)\s*/i, "").trim().toLowerCase()
            const terms = term.length > 0 ? term.split(/\s+/) : []
            const src = root.allKaomojis
            const scored = []
            if (terms.length === 0) {
                for (let i = 0; i < src.length && i < 140; i++) {
                    const it = src[i]
                    scored.push({ s: 100, row: { kind: "kaomoji", kaomoji: it.e, name: it.e, sub: it.k } })
                }
            } else {
                for (let i = 0; i < src.length; i++) {
                    const it = src[i]
                    const s = (terms.length === 1 && it.e.indexOf(terms[0]) >= 0) ? 200 : Fuzzy.scoreAll(terms, it.k, it._t)
                    if (s > 0) scored.push({ s: s, row: { kind: "kaomoji", kaomoji: it.e, name: it.e, sub: it.k } })
                }
                scored.sort((a, b) => b.s - a.s)
            }
            return { mode: "kaomoji", headerLabel: "KAOMOJI", results: scored.slice(0, 140).map(x => x.row) }
        }

        // 8) VAULT / CLIPBOARD STUDIO
        if (ql === "fav" || ql.startsWith("fav ") || ql === "favs" || ql.startsWith("favs ") || ql === "star" || ql.startsWith("star ") || ql === "saved" || ql.startsWith("saved ")) {
            const term = q.replace(/^(favs?|star|saved)\s*/i, "").trim()
            return { mode: "fav", headerLabel: "VAULT", results: root._queryClipboardInternal(term, "fav", true) }
        }
        if (ql === "clip" || ql.startsWith("clip ") || ql === "cb" || ql.startsWith("cb ") || ql.startsWith("v:") || ql === "paste" || ql.startsWith("paste ")) {
            let term = ""
            if (ql.startsWith("v:")) term = q.slice(2).trim()
            else if (ql.startsWith("clip")) term = q.slice(4).trim()
            else if (ql.startsWith("paste")) term = q.slice(5).trim()
            else if (ql.startsWith("cb")) term = q.slice(2).trim()
            return { mode: "clipboard", headerLabel: "CLIPBOARD", results: root._queryClipboardInternal(term, "all", false) }
        }

        // 9) COMMANDS MODE (plus quick >note, >alarm, >timer, >theme, >skin!)
        if (q.startsWith(">")) {
            const body = q.slice(1).trim()
            const bl = body.toLowerCase()
            if (bl.startsWith("note ")) {
                const nt = body.slice(5).trim()
                return { mode: "cmd", headerLabel: "QUICK NOTE", results: nt ? [{ kind: "cmd", name: "Create Note: " + nt, sub: "Saves to Hub Notes · Enter", icon: "note", cmd: { act: () => { Notes.createNote(nt.slice(0, 32), nt); Notifs.notifySystem("NOTES", "CREATED", nt, 1); ShellState.closePanel() } } }] : [] }
            }
            if (bl.startsWith("theme ")) {
                const tt = body.slice(6).trim().toLowerCase()
                return { mode: "cmd", headerLabel: "THEMES", results: (Theme.catalog || []).filter(t => !tt || t.name.toLowerCase().indexOf(tt) >= 0 || t.id.indexOf(tt) >= 0).map(t => ({ kind: "cmd", name: "Theme: " + t.name, sub: t.kind.toUpperCase() + " palette", icon: "star", cmd: { act: () => { Config.setValue("theme.active", t.id); ShellState.closePanel() } } })) }
            }
            if (bl.startsWith("skin ")) {
                const st = body.slice(5).trim().toLowerCase()
                return { mode: "cmd", headerLabel: "SKINS", results: (PluginManager.uiPlugins || []).filter(p => !st || p.name.toLowerCase().indexOf(st) >= 0 || p.id.indexOf(st) >= 0).map(p => ({ kind: "cmd", name: "Skin: " + p.name, sub: String(p.description || ""), icon: "star", cmd: { act: () => { PluginManager.setUiPlugin(p.id); ShellState.closePanel() } } })) }
            }
            if (bl === "win" || bl.startsWith("win ") || bl === "window" || bl.startsWith("window ")) {
                const wt = body.replace(/^windows?\s*/i, "").trim().toLowerCase()
                return { mode: "cmd", headerLabel: "WINDOWS", results: root._openWindowsList(wt) }
            }
            if (bl === "wifi" || bl.startsWith("wifi ") || bl === "net" || bl.startsWith("net ")) {
                const wft = body.replace(/^(wifi|net)\s*/i, "").trim().toLowerCase()
                if ((Network.networks || []).length === 0 && Network.wifiEnabled && !Network.wifiScanning) {
                    Network.scanWifi(false)
                }
                const nets = (Network.networks || []).filter(n => !wft || String(n.ssid || "").toLowerCase().indexOf(wft) >= 0)
                const rows = nets.slice(0, 20).map(n => ({
                    kind: "cmd",
                    name: String(n.ssid || "Hidden") + (n.active ? "  · Connected" : ""),
                    sub: (n.signal || 0) + "% · " + (n.security || "Open") + (n.saved ? " · Saved" : ""),
                    icon: "wifi",
                    cmd: {
                        act: () => {
                            if (n.active) {
                                Network.disconnectWifi()
                            } else if (n.saved || !n.security || String(n.security).toLowerCase() === "open") {
                                Network.connectWifi(n.ssid, "")
                            } else {
                                ShellState.openPanel("controlCenter")
                                return
                            }
                            ShellState.closePanel()
                        }
                    }
                }))
                if (rows.length === 0) {
                    rows.push({ kind: "cmd", name: Network.wifiEnabled ? "Scan Wi-Fi Networks" : "Turn Wi-Fi On", sub: Network.wifiEnabled ? "Refresh available networks" : "Wi-Fi radio is currently off", icon: "wifi", cmd: { act: () => { if (!Network.wifiEnabled) Network.toggleWifi(); Network.scanWifi(true) } } })
                }
                return { mode: "cmd", headerLabel: "WI-FI", results: rows }
            }
            if (bl === "bt" || bl.startsWith("bt ") || bl === "bluetooth" || bl.startsWith("bluetooth ")) {
                const btt = body.replace(/^(bt|bluetooth)\s*/i, "").trim().toLowerCase()
                if ((Network.btDevices || []).length === 0 && Network.btEnabled) {
                    Network.refreshBt()
                }
                const devs = (Network.btDevices || []).filter(d => !btt || String(d.name || d.mac || "").toLowerCase().indexOf(btt) >= 0)
                const rows = devs.slice(0, 20).map(d => ({
                    kind: "cmd",
                    name: String(d.name || d.mac || "Device") + (d.connected ? "  · Connected" : ""),
                    sub: (d.connected ? "Enter disconnects" : "Enter connects") + (d.battery >= 0 ? (" · " + d.battery + "% battery") : ""),
                    icon: "bluetooth",
                    cmd: { act: () => { Network.toggleBtDevice(d.mac, !!d.connected); ShellState.closePanel() } }
                }))
                if (rows.length === 0) {
                    rows.push({ kind: "cmd", name: Network.btEnabled ? "Scan Bluetooth Devices" : "Turn Bluetooth On", sub: Network.btEnabled ? "Refresh paired & nearby devices" : "Bluetooth is currently off", icon: "bluetooth", cmd: { act: () => { if (!Network.btEnabled) Network.toggleBt(); Network.refreshBt() } } })
                }
                return { mode: "cmd", headerLabel: "BLUETOOTH", results: rows }
            }
            const term = bl
            const terms = term.length > 0 ? term.split(/\s+/) : []
            const scored = []
            for (let i = 0; i < root.cmdList.length; i++) {
                const c = root.cmdList[i]
                const hay = c._hay || (c.name + " " + c.id + " " + c.sub).toLowerCase()
                const s = terms.length === 0 ? 100 : Fuzzy.scoreAll(terms, hay, c._t || null)
                if (s > 0) scored.push({ s: s, row: { kind: "cmd", cmd: c, name: c.name, sub: c.sub, icon: c.icon, toggleOn: c.toggleState ? c.toggleState() : undefined } })
            }
            scored.sort((a, b) => b.s - a.s)
            return { mode: "cmd", headerLabel: "COMMANDS", results: scored.map(x => x.row) }
        }

        // 10) AI-FEEL CALCULATOR MODE (Tape + ans chaining + NLP + Dev Brain + Multi-Base!)
        if (q === "=") {
            const tapeRows = root.calcTape.map(t => ({ kind: "calc", value: t.value, expr: t.expr, name: "= " + t.value, sub: t.expr + " · Enter copies", copyText: t.value }))
            const hints = tapeRows.length > 0 ? tapeRows : [
                { kind: "calc", action: "populate_query", value: "loan 20000 at 6.5% for 5 years", name: "loan 20000 at 6.5% for 5 years", sub: "Finance · monthly payment & total interest", copyText: "loan 20000 at 6.5% for 5 years" },
                { kind: "calc", action: "populate_query", value: "download 50gb at 100mbps", name: "download 50gb at 100mbps", sub: "Network · exact download ETA", copyText: "download 50gb at 100mbps" },
                { kind: "calc", action: "populate_query", value: "quad 1 -5 6", name: "quad 1 -5 6", sub: "Algebra · roots, discriminant & vertex", copyText: "quad 1 -5 6" },
                { kind: "calc", action: "populate_query", value: "is 97 prime", name: "is 97 prime", sub: "Number theory · primality & prime factors", copyText: "is 97 prime" },
                { kind: "calc", action: "populate_query", value: "chmod 755", name: "chmod 755", sub: "Dev · octal ↔ rwxr-xr-x · CIDR · HTTP · ASCII", copyText: "chmod 755" },
                { kind: "calc", action: "populate_query", value: "bmi 75 180", name: "bmi 75 180", sub: "Health · BMI category & healthy range", copyText: "bmi 75 180" },
                { kind: "calc", action: "populate_query", value: "avg 10, 20, 30, 40", name: "avg 10, 20, 30, 40", sub: "Stats · avg, sum, median, min, max, stddev", copyText: "avg 10, 20, 30, 40" }
            ]
            return {
                mode: "calc",
                headerLabel: "SMART CALC",
                results: hints
            }
        }
        const rawExpr = q.startsWith("=") ? q.slice(1).trim() : q
        const ansNumeric = /^-?\d+(?:\.\d+)?(?:e[+-]?\d+)?$/i.test(String(root.lastCalcAns || "").trim())
        const subExpr = ansNumeric ? rawExpr.replace(/\bans\b/gi, String(root.lastCalcAns).trim()) : rawExpr
        if (q.startsWith("=") && subExpr.length > 0) {
            const nlpHit = NlpQuick.evalNlp(subExpr)
            if (nlpHit) {
                return {
                    mode: "calc",
                    headerLabel: "SMART CALC",
                    results: [{ kind: nlpHit.kind, value: nlpHit.value, expr: rawExpr, name: nlpHit.title, sub: nlpHit.sub, copyText: nlpHit.copyText, action: nlpHit.action, minutes: nlpHit.minutes, hour: nlpHit.hour, minute: nlpHit.minute, label: nlpHit.label }]
                }
            }
            const genHit = root._inlineGenerator(subExpr, subExpr.toLowerCase())
            if (genHit) {
                return { mode: "calc", headerLabel: "SMART CALC", results: [genHit] }
            }
        }
        if (root.looksLikeMath(subExpr) || (q.startsWith("=") && subExpr.length > 0)) {
            const val = root.evalMath(subExpr)
            if (val !== null) {
                const out = []
                let extraSub = rawExpr + " · Enter copies · Shift+Enter chains"
                const num = Number(val)
                if (/^-?\d+$/.test(val) && num >= 0 && num <= 65535) {
                    extraSub = "HEX 0x" + num.toString(16).toUpperCase() + " · BIN 0b" + num.toString(2) + " · " + rawExpr
                }
                out.push({ kind: "calc", value: val, expr: rawExpr, name: "= " + val, sub: extraSub, copyText: val })
                if (/^-?\d+$/.test(val) && num >= 0 && num <= 65535) {
                    out.push({ kind: "calc", value: "0x" + num.toString(16).toUpperCase(), expr: rawExpr, name: "0x" + num.toString(16).toUpperCase(), sub: "Hexadecimal · Enter copies", copyText: "0x" + num.toString(16).toUpperCase() })
                    if (num <= 255) {
                        out.push({ kind: "calc", value: "0b" + num.toString(2), expr: rawExpr, name: "0b" + num.toString(2), sub: "Binary · Enter copies", copyText: "0b" + num.toString(2) })
                    }
                }
                return {
                    mode: "calc",
                    headerLabel: "SMART CALC",
                    results: out
                }
            }
        }

        // 11) BLENDED DEFAULT SPOTLIGHT (Inline Generators + NLP + Open Windows + Frecency Apps + Settings + Commands + Web Fallback)
        const blended = []
        if (ql.length > 0) {
            const gen = root._inlineGenerator(q, ql)
            if (gen) blended.push({ s: 999, row: gen })
            const nlp = NlpQuick.evalNlp(q)
            if (nlp) blended.push({ s: 980, row: { kind: nlp.kind, value: nlp.value, name: nlp.title, sub: nlp.sub, copyText: nlp.copyText, action: nlp.action, minutes: nlp.minutes, hour: nlp.hour, minute: nlp.minute, label: nlp.label } })
        }

        const terms = ql.length > 0 ? ql.split(/\s+/) : []
        const nowMs = Date.now()
        if (terms.length > 0) {
            // Matching open windows (boosted so "disc" switches to running Discord!)
            const wins = root._openWindowsList(ql)
            for (let wi = 0; wi < wins.length && wi < 3; wi++) {
                const wr = wins[wi]
                wr.badge = "SWITCH · WS " + (wr.workspaceId || "?")
                blended.push({ s: 195 - wi, row: wr })
            }
        }

        const src = root._appIndex
        for (let i = 0; i < src.length; i++) {
            const a = src[i]
            let s = 100
            if (terms.length > 0) {
                s = Fuzzy.scoreAll(terms, a.nameLower, a.nameTokens) * 1.4
                if (s <= 0) s = Fuzzy.scoreAll(terms, a.fullHay, a.fullTokens)
                if (s <= 0) continue
            }
            const boost = Fuzzy.frecencyBoost(root.frecency["app:" + a.id], q, nowMs)
            blended.push({ s: s + boost, row: { kind: "app", appId: a.id, entry: a.entry, name: a.name, sub: a.sub, icon: a.icon } })
        }

        if (terms.length > 0) {
            // Settings Registry deep-jump matches (cached across keystrokes)
            const tCount = (Theme.catalog || []).length
            const pSettings = (PluginManager.activeUi && Array.isArray(PluginManager.activeUi.settings)) ? PluginManager.activeUi.settings : []
            const sKey = tCount + ":" + PluginManager.activeUiId + ":" + pSettings.length
            if (root._cachedSettingsKey !== sKey) {
                root._cachedSettingsKey = sKey
                root._cachedSettingsIndex = SettingsRegistry.searchIndex(tCount, pSettings)
            }
            const sIdx = root._cachedSettingsIndex
            for (let si = 0; si < sIdx.length; si++) {
                const sit = sIdx[si]
                const hay = (String(sit.title) + " " + String(sit.desc) + " " + (Array.isArray(sit.keywords) ? sit.keywords.join(" ") : "")).toLowerCase()
                const ss = Fuzzy.scoreAll(terms, hay, null)
                if (ss > 0) {
                    blended.push({
                        s: ss * 0.85,
                        row: { kind: "setting", section: sit.section, rowId: sit.rowId, advanced: !!sit.advanced, name: sit.title, sub: "Settings · " + sit.desc, icon: "gear" }
                    })
                }
            }
            // Quick commands & live toggles
            for (let j = 0; j < root.cmdList.length; j++) {
                const c = root.cmdList[j]
                const sh = c._shortHay || (c.name + " " + c.id).toLowerCase()
                const cs = Fuzzy.scoreAll(terms, sh, c._shortT || null)
                if (cs > 0) blended.push({ s: cs + Fuzzy.frecencyBoost(root.frecency["cmd:" + c.id], q, nowMs), row: { kind: "cmd", cmd: c, name: c.name, sub: c.sub, icon: c.icon, toggleOn: c.toggleState ? c.toggleState() : undefined } })
            }
        }

        blended.sort((x, y) => (y.s - x.s) || String(x.row.name).localeCompare(String(y.row.name)))
        const out = []
        for (let k = 0; k < blended.length && k < 60; k++) out.push(blended[k].row)

        // Fallback Web Search row when typing a non-prefix query
        if (ql.length >= 2 && out.length < 5) {
            const b = root.webBangs[Config.spotlightDefaultBang] || root.webBangs.g
            out.push({ kind: "web", bang: Config.spotlightDefaultBang, url: b.url + encodeURIComponent(q), name: "Search " + b.name + " for \"" + q + "\"", sub: "Opens detached browser · Enter" })
        }
        return { mode: "apps", headerLabel: "SPOTLIGHT", results: out }
    }

    // ---- Universal Ctrl+K Action Panel Builder ----
    function buildActions(item) {
        if (!item) return []
        const k = item.kind
        const out = []
        if (k === "app") {
            out.push({ id: "launch", label: "Launch", hint: "Enter", run: () => root.activate(item, null, {}) })
            out.push({ id: "term", label: "Launch in Terminal", hint: "Shift+Enter", run: () => root.activate(item, null, { inTerminal: true }) })
            if (item.entry && item.entry.command) out.push({ id: "copycmd", label: "Copy Command", hint: "", run: () => Clipboard.copyText(item.entry.command.join(" "), "COMMAND", false) })
        } else if (k === "window") {
            out.push({ id: "focus", label: "Focus Window", hint: "Enter", run: () => { Compositor.focusToplevel(item.toplevel); ShellState.closePanel() } })
            out.push({ id: "float", label: "Toggle Floating", hint: "", run: () => Compositor.toggleToplevelFloating(item.toplevel) })
            out.push({ id: "fs", label: "Toggle Fullscreen", hint: "", run: () => Compositor.toggleToplevelFullscreen(item.toplevel) })
            out.push({ id: "pin", label: "Pin Across Workspaces", hint: "", run: () => Compositor.pinToplevel(item.toplevel) })
            out.push({ id: "close", label: "Close Window", hint: "Ctrl+D", run: () => Compositor.closeToplevel(item.toplevel) })
            out.push({ id: "killpid", label: "Force Kill PID", hint: "", run: () => Compositor.killToplevelPid(item.toplevel) })
        } else if (k === "file") {
            out.push({ id: "open", label: "Open File", hint: "Enter", run: () => { Clipboard.openFile(item.path); ShellState.closePanel() } })
            out.push({ id: "reveal", label: "Reveal Folder", hint: "Shift+Enter", run: () => { const d = item.path.slice(0, item.path.lastIndexOf("/")) || "/"; Clipboard.openFile(d); ShellState.closePanel() } })
            out.push({ id: "copypath", label: "Copy Path", hint: "", run: () => Clipboard.copyText(item.path, "PATH", false) })
            out.push({ id: "trash", label: "Move to Trash", hint: "", run: () => { Quickshell.execDetached(["gio", "trash", item.path]); Notifs.notifySystem("FILES", "TRASHED", item.name, 1) } })
        } else if (k === "clip") {
            out.push({ id: "copy", label: "Copy", hint: "Enter", run: () => root.activate(item, null, {}) })
            if (!item.isImage && item.unlocked) out.push({ id: "paste", label: "Paste Directly", hint: "Shift+Enter", run: () => { Clipboard.pasteTextDirect(Clipboard.fullTextFor(item.id) || item.text, "PASTED", item.locked); ShellState.closePanel() } })
            if (item.isUrl && item.unlocked) out.push({ id: "openurl", label: "Open URL", hint: "Ctrl+O", run: () => { Clipboard.openUrl(item.text); ShellState.closePanel() } })
            out.push({ id: "stack", label: Clipboard.stackPosition(item.id) > 0 ? "Remove from Paste Stack" : "Add to Paste Stack", hint: "Ctrl+Space", run: () => Clipboard.toggleStack(item.id) })
            out.push({ id: "diff", label: Clipboard.diffMarkId === item.id ? "Clear Diff Mark" : "Mark for Diff", hint: "Ctrl+M", run: () => Clipboard.toggleDiffMark(item.id) })
            out.push({ id: "fav", label: item.favorite ? "Unstar Favorite" : "Star Favorite", hint: "Ctrl+S", run: () => Clipboard.toggleFavorite(item.id) })
            if (!item.isImage && item.unlocked) out.push({ id: "note", label: "Create Note from Clip", hint: "", run: () => Clipboard.sendToNote(item.id) })
            if (!item.locked || item.unlocked) out.push({ id: "del", label: "Delete", hint: "Ctrl+D", run: () => Clipboard.removeEntry(item.id) })
        } else if (k === "calc") {
            out.push({ id: "copy", label: "Copy Result", hint: "Enter", run: () => Clipboard.copyText(item.copyText || item.value, "COPIED", false) })
        } else if (k === "note") {
            out.push({ id: "open", label: "Open in Notes", hint: "Enter", run: () => { Notes.selectedId = item.id; ShellState.openDashboardTab("notes") } })
            out.push({ id: "copy", label: "Copy Note Body", hint: "", run: () => Clipboard.copyText(item.body || item.name, "NOTE", false) })
        }
        return out
    }

    // Unified activator. Returns false if caller must open password unlock modal first.
    function activate(item, onNeedUnlock, opts) {
        if (!item) return false
        const keep = !!(opts && opts.keepOpen)
        const directPaste = !!(opts && opts.directPaste)
        const inTerm = !!(opts && opts.inTerminal)
        const closeIfNeeded = () => { if (!keep) ShellState.closePanel() }

        if (item.kind === "emoji") {
            root._recordRecentEmoji(item.emoji, item.name)
            if (directPaste) Clipboard.pasteTextDirect(item.emoji, "EMOJI", false)
            else Clipboard.copyText(item.emoji, "EMOJI", false)
            closeIfNeeded()
            return true
        }
        if (item.kind === "kaomoji") {
            if (directPaste) Clipboard.pasteTextDirect(item.kaomoji, "KAOMOJI", false)
            else Clipboard.copyText(item.kaomoji, "KAOMOJI", false)
            closeIfNeeded()
            return true
        }
        if (item.kind === "snippet") {
            const exp = Clipboard.expandSnippet(item.snippet.body)
            if (directPaste) Clipboard.pasteTextDirect(exp, "SNIPPET", false)
            else Clipboard.copyText(exp, "SNIPPET", false)
            closeIfNeeded()
            return true
        }
        if (item.kind === "clip") {
            if (item.locked && !item.unlocked) {
                if (typeof onNeedUnlock === "function") onNeedUnlock(item.id)
                return false
            }
            if (item.isImage) {
                Clipboard.copyImage(item.id)
                closeIfNeeded()
                return true
            }
            const lbl = item.isUrl ? String(item.domain || "LINK").toUpperCase() : "CLIPBOARD"
            const full = Clipboard.fullTextFor(item.id) || item.text
            if (directPaste || Config.clipboardEnterPastes) Clipboard.pasteTextDirect(full, lbl, item.locked)
            else Clipboard.copyText(full, lbl, item.locked)
            closeIfNeeded()
            return true
        }
        if (item.kind === "calc") {
            if (item.action === "populate_query") {
                ShellState.launcherPrefix = "=" + String(item.value || "")
                return true
            }
            if (item.action === "nlp_timer") {
                const noteId = Notes.createNote(item.label, "Reminder timer")
                if (noteId >= 0) Notes.setNoteTimer(noteId, item.minutes)
                Notifs.notifySystem("REMINDER", "SET (" + item.minutes + "M)", item.label, 1)
                closeIfNeeded()
                return true
            }
            if (item.action === "nlp_alarm") {
                Alarms.addAlarm(item.hour, item.minute, item.label)
                Notifs.notifySystem("ALARM", "SET", item.title, 1)
                closeIfNeeded()
                return true
            }
            if (item.expr && item.value) root._recordCalc(item.expr, item.value)
            if (item.isSecretGen) Clipboard.copySecretTransient(item.copyText || item.value, "GENERATED PASSWORD")
            else Clipboard.copyText(item.copyText || item.value, "COPIED", false)
            closeIfNeeded()
            return true
        }
        if (item.kind === "window") {
            Compositor.focusToplevel(item.toplevel)
            closeIfNeeded()
            return true
        }
        if (item.kind === "file") {
            if (inTerm) {
                const dir = item.path.slice(0, item.path.lastIndexOf("/")) || "/"
                Clipboard.openFile(dir)
            } else {
                Clipboard.openFile(item.path)
            }
            closeIfNeeded()
            return true
        }
        if (item.kind === "web") {
            Clipboard.openUrl(item.url)
            closeIfNeeded()
            return true
        }
        if (item.kind === "setting") {
            ShellState.openSettings(item.section, item.rowId, item.advanced)
            return true
        }
        if (item.kind === "note") {
            Notes.selectedId = item.id
            ShellState.openDashboardTab("notes")
            return true
        }
        if (item.kind === "alarm") {
            Alarms.toggleAlarm(item.id)
            return true
        }
        if (item.kind === "ssh") {
            root.launchInTerminal(["ssh", item.host], false)
            closeIfNeeded()
            return true
        }
        if (item.kind === "kill") {
            const sig = inTerm ? "-9" : "-15"
            Quickshell.execDetached(["kill", sig, String(item.pid)])
            Notifs.notifySystem("PROCESS", inTerm ? "SIGKILL SENT" : "SIGTERM SENT", item.procName + " (" + item.pid + ")", 1)
            root.refreshKillList()
            return true
        }
        if (item.kind === "svc") {
            Quickshell.execDetached(["systemctl", "--user", item.activeState === "active" ? "restart" : "start", item.unit])
            Notifs.notifySystem("SERVICE", item.activeState === "active" ? "RESTARTED" : "STARTED", item.unit, 1)
            root.refreshSvcList()
            return true
        }
        if (item.kind === "shell") {
            root.launchInTerminal(item.shellCmd, inTerm)
            closeIfNeeded()
            return true
        }
        if (item.kind === "pkg") {
            root.launchPkgInfoInTerminal(item.pkgName)
            closeIfNeeded()
            return true
        }
        if (item.kind === "cmd") {
            if (item.cmd && item.cmd.id) root.recordLaunch("cmd:" + item.cmd.id, "")
            if (item.cmd && typeof item.cmd.act === "function") item.cmd.act()
            return true
        }
        if (item.kind === "app") {
            if (item.appId) root.recordLaunch("app:" + item.appId, "")
            try {
                const e = item.entry
                const cmd = []
                if (e && e.command) {
                    for (let i = 0; i < e.command.length; i++) cmd.push(String(e.command[i]))
                }
                const hint = String((e && (e.id || e.name)) || "app")
                const cwd = String((e && e.workingDirectory) || "")
                if (inTerm || (e && e.runInTerminal)) {
                    if (cmd.length > 0) root.launchIsolated(["sh", "-c", "for t in kitty foot alacritty wezterm xterm; do command -v \"$t\" >/dev/null 2>&1 && exec \"$t\" -e \"$@\"; done; exec \"$@\"", "sh"].concat(cmd), hint, cwd)
                    else if (e) e.execute()
                } else if (cmd.length > 0) {
                    root.launchIsolated(cmd, hint, cwd)
                } else if (e) {
                    e.execute()
                }
            } catch (err) {}
            closeIfNeeded()
            return true
        }
        return false
    }

    function submitVaultPasswordAsync(kind, id, password, cb) {
        const pw = String(password || "")
        if (pw.length === 0) { if (cb) cb({ ok: false, error: "ENTER A PASSWORD" }); return }
        if (kind === "set") {
            Clipboard.lockWithPasswordAsync(id, pw, function(ok, err) {
                if (ok) Notifs.notifySystem("VAULT", "ITEM LOCKED", "Encrypted with Argon2id + XChaCha20-Poly1305.", 1)
                if (cb) cb({ ok: ok, error: ok ? "" : (err || "VAULT ERROR") })
            })
            return
        }
        if (kind === "unlock") {
            Clipboard.unlockForSessionAsync(id, pw, function(ok, err) {
                if (cb) cb({ ok: ok, error: ok ? "" : (err || "WRONG PASSWORD!") })
            })
            return
        }
        if (kind === "removelock") {
            Clipboard.removeLockAsync(id, pw, function(ok, err) {
                if (ok) Notifs.notifySystem("VAULT", "LOCK REMOVED", "Password protection removed.", 1)
                if (cb) cb({ ok: ok, error: ok ? "" : (err || "WRONG PASSWORD!") })
            })
            return
        }
        if (cb) cb({ ok: false, error: "UNKNOWN ACTION" })
    }

    function submitVaultPassword(kind, id, password) {
        const pw = String(password || "")
        if (pw.length === 0) return { ok: false, error: "ENTER A PASSWORD" }
        if (kind === "set") { Clipboard.lockWithPasswordAsync(id, pw, null); return { ok: true, error: "" } }
        if (kind === "unlock") return Clipboard.unlockForSession(id, pw) ? { ok: true, error: "" } : { ok: false, error: "WRONG PASSWORD!" }
        if (kind === "removelock") return Clipboard.removeLock(id, pw) ? { ok: true, error: "" } : { ok: false, error: "WRONG PASSWORD!" }
        return { ok: false, error: "UNKNOWN ACTION" }
    }
}
