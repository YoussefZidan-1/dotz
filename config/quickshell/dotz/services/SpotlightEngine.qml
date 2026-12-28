pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "../utils/math.js" as MathUtil
import "../utils/fuzzy.js" as Fuzzy
import "../utils/clipUtils.js" as ClipUtils

// Unified Smart Spotlight Engine — SINGLE source of truth for EVERY UI skin!
// Powers Sonic Mania, Minecraft Classic, and every future drop-in UI plugin
// with 100% feature parity (zero copy-pasted launcher logic or missing modes!):
//   - apps      : Fuzzy DesktopEntries app search
//   - emoji     : Lazy-loaded 1,934 Unicode emojis + 1,582 kaomojis (`:`)
//   - kaomoji   : Lazy-loaded 1,582 kaomojis (`kao ` / `k:`)
//   - clipboard : Persistent clipboard history + link previews (`clip `)
//   - fav       : Pinned Favorites & password-locked vault (`fav `)
//   - calc      : Safe recursive-descent math evaluator (`=` or auto-math)
//   - cmd       : System, Hub, Theme, Wallpaper & Plugin commands (`>` / `/`)
Singleton {
    id: root

    // Declarative mode strip metadata consumed by EVERY skin's launcher renderer
    readonly property var modes: [
        { id: "apps",      label: "Apps",      prefix: "",      hint: "Search apps, =math, :emoji, >cmd..." },
        { id: "emoji",     label: "Emoji",     prefix: ":",     hint: "Search 1,934 emojis + 1,582 kaomojis..." },
        { id: "kaomoji",   label: "Kaomoji",   prefix: "kao ",  hint: "Search 1,582 kaomojis..." },
        { id: "clipboard", label: "Clipboard", prefix: "clip ", hint: "Filter clipboard history..." },
        { id: "fav",       label: "Vault",     prefix: "fav ",  hint: "Filter pinned & locked favorites..." },
        { id: "calc",      label: "Calc",      prefix: "=",     hint: "e.g. 15% of 240, sqrt(144), 0xff" },
        { id: "cmd",       label: "Commands",  prefix: ">",     hint: "Search dotz commands..." }
    ]

    property var allEmojis: []
    property var allKaomojis: []
    property bool _emojisLoaded: false
    property bool _kaomojisLoaded: false
    property bool emojisReady: false
    property bool kaomojisReady: false
    property int dataVersion: 0

    property var _appIndex: []
    readonly property var apps: DesktopEntries.applications ? DesktopEntries.applications.values : []
    readonly property string launchScript: Qt.resolvedUrl("../scripts/launch-app.sh").toString().replace(/^file:\/\//, "")

    function launchIsolated(cmd, hint, workDir) {
        if (!cmd || cmd.length === 0) return false
        const args = [root.launchScript, "--hint", String(hint || "app")]
        if (workDir && String(workDir).length > 0) {
            args.push("--cwd", String(workDir))
        }
        args.push("--")
        for (let i = 0; i < cmd.length; i++) args.push(String(cmd[i]))
        Quickshell.execDetached(args)
        return true
    }

    readonly property var cmdList: [
        { id: "settings",    name: "Settings",            sub: "Theme, Bar, Depth Wallpaper & Alerts", icon: "star",   act: () => ShellState.openSettings("appearance") },
        { id: "plugins",     name: "UI Plugins & Skins",  sub: "Swap shell skin, colors & widgets",    icon: "star",   act: () => ShellState.openSettings("plugins") },
        { id: "wallpapers",  name: "Wallpaper Picker",    sub: "Animated wallpaper & mood selector",   icon: "moon",   act: () => { ShellState.closePanel(); ShellState.toggleWallpaperPicker() } },
        { id: "themes",      name: "Theme Picker",        sub: "Animated color theme selector",        icon: "star",   act: () => { ShellState.closePanel(); ShellState.toggleThemePicker() } },
        { id: "depth",       name: "Depth Wallpaper",     sub: "Configure layers & edit clock widget", icon: "moon",   act: () => ShellState.openSettings("depth") },
        { id: "taskmgr",     name: "Task Manager",        sub: "Processes, Performance & Services",    icon: "star",   act: () => { ShellState.closePanel(); TaskMgr.openWindow() } },
        { id: "favs",        name: "Favorites Vault",     sub: "Pinned & password-locked clipboard",   icon: "star",   act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = "fav " } },
        { id: "clipboard",   name: "Clipboard History",   sub: "All saved copied items & links",       icon: "note",   act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = "clip " } },
        { id: "emoji",       name: "Emoji Picker",        sub: "Search 1,934 emojis + 1,582 kaomojis", icon: "star",   act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = ":" } },
        { id: "kaomoji",     name: "Kaomoji Picker",      sub: "Search 1,582 kaomojis",                icon: "star",   act: () => { ShellState.launcherPrefix = ""; ShellState.launcherPrefix = "kao " } },
        { id: "lock",        name: "Lock Screen",         sub: "Lock desktop with shell lock screen",  icon: "lock",   act: () => ShellState.lockScreen() },
        { id: "power",       name: "Power Menu",          sub: "Open shutdown / reboot / sleep menu",  icon: "power",  act: () => ShellState.openPanel("power") },
        { id: "reboot",      name: "Reboot",              sub: "Restart the computer",                 icon: "reboot", act: () => { ShellState.closePanel(); Quickshell.execDetached(["systemctl", "reboot"]) } },
        { id: "suspend",     name: "Suspend / Sleep",     sub: "Put device to sleep",                  icon: "moon",   act: () => { ShellState.closePanel(); Quickshell.execDetached(["systemctl", "suspend"]) } },
        { id: "logout",      name: "Logout",              sub: "Exit compositor session",              icon: "logout", act: () => { ShellState.closePanel(); ShellState.exitSession() } },
        { id: "hub",         name: "Main Menu Hub",       sub: "Open Hub dashboard",                   icon: "star",   act: () => ShellState.openDashboardTab("home") },
        { id: "media",       name: "Sound Test / Media",  sub: "Open music player & real cava",        icon: "note",   act: () => ShellState.openDashboardTab("media") },
        { id: "notes",       name: "Notes",               sub: "Persistent notes with timers",         icon: "star",   act: () => ShellState.openDashboardTab("notes") },
        { id: "calendar",    name: "Calendar",            sub: "Open monthly calendar view",           icon: "star",   act: () => ShellState.openDashboardTab("calendar") },
        { id: "pomodoro",    name: "Pomodoro Timer",      sub: "Focus & break countdown timer",        icon: "bell",   act: () => ShellState.openDashboardTab("pomodoro") },
        { id: "clocks",      name: "Clocks & Alarms",     sub: "Custom clock, alarms & stopwatch",     icon: "bell",   act: () => ShellState.openDashboardTab("clock") },
        { id: "alerts",      name: "Notification Center", sub: "View saved alerts history",            icon: "bell",   act: () => ShellState.openPanel("notifications") },
        { id: "clearclip",   name: "Clear History",       sub: "Clears non-favorite clipboard items",  icon: "ring",   act: () => { Clipboard.clearAll(); Notifs.notifySystem("CLIPBOARD", "CLEANED", "Favorites & locked items kept safe.", 1); ShellState.closePanel() } },
        { id: "clearnotifs", name: "Clear Notifications", sub: "Delete all saved notifications",       icon: "bell",   act: () => { Notifs.clearHistory(); ShellState.closePanel() } },
        { id: "shotregion",  name: "Screenshot Region",   sub: "Select area (PNG -> clipboard & file)",icon: "star",   act: () => { ShellState.closePanel(); Screenshot.captureRegion() } },
        { id: "shotscreen",  name: "Screenshot Screen",   sub: "Full screen (PNG -> clipboard & file)",icon: "star",   act: () => { ShellState.closePanel(); Screenshot.captureScreen() } },
        { id: "shotwindow",  name: "Screenshot Window",   sub: "Active window (PNG -> clipboard)",     icon: "star",   act: () => { ShellState.closePanel(); Screenshot.captureWindow() } },
        { id: "rectoggle",   name: "Toggle Screen Record",sub: "Start / stop 60fps recording",         icon: "ring",   act: () => { ShellState.closePanel(); Screenshot.toggleRecording() } }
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
    }

    function ensureKaomojisLoaded() {
        if (!root._kaomojisLoaded) root._kaomojisLoaded = true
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
            } catch (e) {
                console.warn("dotz: failed parsing emojis.json:", e)
            }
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
            } catch (e) {
                console.warn("dotz: failed parsing kaomojis.json:", e)
            }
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
        if (mode === "emoji") return "EMOJI"
        if (mode === "kaomoji") return "KAOMOJI"
        if (mode === "fav") return "FAVORITES"
        if (mode === "clipboard") return "CLIPBOARD"
        if (mode === "calc") return "CALCULATOR"
        if (mode === "cmd") return "COMMANDS"
        return "START MENU"
    }

    function buildClipRow(r) {
        const unlocked = !r.locked || Clipboard.isUnlocked(r.id)
        const isImg = !!r.isImage
        const txt = r.locked
            ? (unlocked ? (Clipboard.unlockedText(r.id) || String(r.text || "")) : "")
            : String(r.text || "")
        const cType = isImg ? "image" : (r.locked && !unlocked ? "text" : String(r.clipType || ClipUtils.detectType(txt)))
        const colorInfo = (!isImg && unlocked && cType === "color") ? ClipUtils.parseColor(txt) : null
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
            unlocked: unlocked
        }
    }

    function _clipMatchesFilter(row, filterId) {
        if (!filterId || filterId === "all") return true
        if (filterId === "img" || filterId === "image" || filterId === "images") return row.isImage
        if (filterId === "link" || filterId === "links" || filterId === "url" || filterId === "urls") return row.isUrl
        if (filterId === "color" || filterId === "colors") return row.clipType === "color"
        if (filterId === "code") return row.clipType === "code" || row.clipType === "json"
        if (filterId === "fav" || filterId === "favs" || filterId === "vault") return row.favorite || row.locked
        if (filterId === "text") return !row.isImage && !row.isUrl && row.clipType !== "color" && row.clipType !== "code" && row.clipType !== "json"
        if (filterId === "secret" || filterId === "secrets") return row.locked || row.sensitive
        return true
    }

    function _queryClipboardInternal(rawTerm, explicitFilter, favOnly) {
        let term = String(rawTerm || "").trim()
        let filterId = explicitFilter || (favOnly ? "fav" : "all")
        const filterMatch = term.match(/^#(img|images?|links?|urls?|colors?|code|favs?|vault|text|secrets?)\b\s*/i)
        if (filterMatch) {
            filterId = filterMatch[1].toLowerCase()
            term = term.slice(filterMatch[0].length).trim()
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
        if (name.indexOf("/") === 0) return "file://" + name
        if (name.indexOf("file:") === 0 || name.indexOf("image:") === 0) return name
        return Quickshell.iconPath(name, "application-x-executable")
    }

    function evalMath(raw) { return MathUtil.evalMath(raw) }
    function looksLikeMath(s) { return MathUtil.looksLikeMath(s) }

    // Unified query evaluator: returns { mode, headerLabel, results }
    function query(raw) {
        const q = String(raw || "").trim()
        const ql = q.toLowerCase()

        // 1) EMOJI MODE (unified: 1,934 emojis + 1,582 kaomojis)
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
                for (let i = 0; i < eSrc.length && scored.length < 90; i++) {
                    const it = eSrc[i]
                    scored.push({ s: 100, row: { kind: "emoji", emoji: it.e, name: it.n, sub: it.k } })
                }
                for (let j = 0; j < kSrc.length && scored.length < limit; j++) {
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

        // 1B) KAOMOJI MODE (all 1,582 kaomojis)
        if (q.startsWith("k:") || ql === "kao" || ql.startsWith("kao ") || ql === "kaomoji" || ql.startsWith("kaomoji ") || ql === "kmj" || ql.startsWith("kmj ") || ql === "romaji" || ql.startsWith("romaji ")) {
            root.ensureKaomojisLoaded()
            const term = q.startsWith("k:")
                ? q.slice(2).trim().toLowerCase()
                : q.replace(/^(kaomoji|kao|kmj|romaji)\s*/i, "").trim().toLowerCase()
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
            const out = []
            for (let m = 0; m < scored.length && m < 140; m++) out.push(scored[m].row)
            return { mode: "kaomoji", headerLabel: "KAOMOJI", results: out }
        }

        // 2) FAVORITES VAULT MODE
        if (ql === "fav" || ql.startsWith("fav ") || ql === "favs" || ql.startsWith("favs ") || ql === "star" || ql.startsWith("star ") || ql === "saved" || ql.startsWith("saved ")) {
            const term = q.replace(/^(favs?|star|saved)\s*/i, "").trim()
            return { mode: "fav", headerLabel: "FAVORITES", results: root._queryClipboardInternal(term, "fav", true) }
        }

        // 3) CLIPBOARD HISTORY MODE (supports #img, #link, #color, #code, #fav, #text, #secret!)
        if (ql === "clip" || ql.startsWith("clip ") || ql === "cb" || ql.startsWith("cb ") || ql.startsWith("v:") || ql === "paste" || ql.startsWith("paste ")) {
            let term = ""
            if (ql.startsWith("v:")) term = q.slice(2).trim()
            else if (ql.startsWith("clip")) term = q.slice(4).trim()
            else if (ql.startsWith("paste")) term = q.slice(5).trim()
            else if (ql.startsWith("cb")) term = q.slice(2).trim()
            return { mode: "clipboard", headerLabel: "CLIPBOARD", results: root._queryClipboardInternal(term, "all", false) }
        }

        // 4) COMMANDS MODE
        if (q.startsWith(">") || q.startsWith("/")) {
            const term = q.slice(1).trim().toLowerCase()
            const terms = term.length > 0 ? term.split(/\s+/) : []
            const scored = []
            for (let i = 0; i < root.cmdList.length; i++) {
                const c = root.cmdList[i]
                const hay = c._hay || (c.name + " " + c.id + " " + c.sub).toLowerCase()
                const s = terms.length === 0 ? 100 : Fuzzy.scoreAll(terms, hay, c._t || null)
                if (s > 0) scored.push({ s: s, row: { kind: "cmd", cmd: c, name: c.name, sub: c.sub, icon: c.icon } })
            }
            scored.sort((a, b) => b.s - a.s)
            return { mode: "cmd", headerLabel: "COMMANDS", results: scored.map(x => x.row) }
        }

        // 5) CALCULATOR MODE
        if (q === "=") {
            return { mode: "calc", headerLabel: "CALCULATOR", results: [] }
        }
        if (root.looksLikeMath(q)) {
            const expr = q.startsWith("=") ? q.slice(1).trim() : q
            const val = root.evalMath(expr)
            if (val !== null) {
                return {
                    mode: "calc",
                    headerLabel: "CALCULATOR",
                    results: [{ kind: "calc", value: val, expr: expr, name: "= " + val, sub: expr + "   (ENTER TO COPY)" }]
                }
            }
        }

        // 6) DEFAULT APPS MODE (+ fuzzy matching on quick commands when searching!)
        const terms = ql.length > 0 ? ql.split(/\s+/) : []
        const scoredApps = []
        const src = root._appIndex
        for (let i = 0; i < src.length; i++) {
            const a = src[i]
            let s = 100
            if (terms.length > 0) {
                s = Fuzzy.scoreAll(terms, a.nameLower, a.nameTokens) * 1.4
                if (s <= 0) s = Fuzzy.scoreAll(terms, a.fullHay, a.fullTokens)
                if (s <= 0) continue
            }
            scoredApps.push({ s: s, row: { kind: "app", entry: a.entry, name: a.name, sub: a.sub, icon: a.icon } })
        }
        if (terms.length > 0) {
            scoredApps.sort((x, y) => (y.s - x.s) || String(x.row.name).localeCompare(String(y.row.name)))
            for (let j = 0; j < root.cmdList.length; j++) {
                const c = root.cmdList[j]
                const sh = c._shortHay || (c.name + " " + c.id).toLowerCase()
                const cs = Fuzzy.scoreAll(terms, sh, c._shortT || null)
                if (cs > 0) scoredApps.push({ s: cs + 2, row: { kind: "cmd", cmd: c, name: c.name, sub: c.sub, icon: c.icon } })
            }
            scoredApps.sort((x, y) => (y.s - x.s) || String(x.row.name).localeCompare(String(y.row.name)))
        } else {
            scoredApps.sort((x, y) => String(x.row.name).localeCompare(String(y.row.name)))
        }
        const out = []
        for (let k = 0; k < scoredApps.length && k < 80; k++) out.push(scoredApps[k].row)
        return { mode: "apps", headerLabel: "START MENU", results: out }
    }

    // Unified item activator. Returns false if caller must open a password unlock modal first.
    function activate(item, onNeedUnlock) {
        if (!item) return false
        if (item.kind === "emoji") {
            Clipboard.copyText(item.emoji, "EMOJI", false)
            ShellState.closePanel()
            return true
        }
        if (item.kind === "kaomoji") {
            Clipboard.copyText(item.kaomoji, "KAOMOJI", false)
            ShellState.closePanel()
            return true
        }
        if (item.kind === "clip") {
            if (item.locked && !item.unlocked) {
                if (typeof onNeedUnlock === "function") onNeedUnlock(item.id)
                return false
            }
            if (item.isImage) {
                Clipboard.copyImage(item.id)
                ShellState.closePanel()
                return true
            }
            Clipboard.copyText(item.text, item.isUrl ? String(item.domain || "LINK").toUpperCase() : "CLIPBOARD", item.locked)
            ShellState.closePanel()
            return true
        }
        if (item.kind === "calc") {
            Clipboard.copyText(item.value, "CALCULATOR", false)
            ShellState.closePanel()
            return true
        }
        if (item.kind === "cmd") {
            if (item.cmd && typeof item.cmd.act === "function") item.cmd.act()
            return true
        }
        if (item.kind === "app") {
            try {
                const e = item.entry
                const cmd = []
                if (e && e.command) {
                    for (let i = 0; i < e.command.length; i++) cmd.push(String(e.command[i]))
                }
                const hint = String((e && (e.id || e.name)) || "app")
                const cwd = String((e && e.workingDirectory) || "")
                if (e && e.runInTerminal) {
                    if (cmd.length > 0) {
                        const termCmd = [
                            "sh", "-c",
                            "for t in kitty foot alacritty wezterm xterm; do command -v \"$t\" >/dev/null 2>&1 && exec \"$t\" -e \"$@\"; done; exec \"$@\"",
                            "sh"
                        ].concat(cmd)
                        root.launchIsolated(termCmd, hint, cwd)
                    } else {
                        e.execute()
                    }
                } else if (cmd.length > 0) {
                    root.launchIsolated(cmd, hint, cwd)
                } else if (e) {
                    e.execute()
                }
            } catch (err) {
                console.warn("dotz: launch failed:", err)
            }
            ShellState.closePanel()
            return true
        }
        return false
    }

    // Shared async Vault password handler (Argon2id + XChaCha20-Poly1305 via dotz-vault!)
    // Calls cb({ ok: bool, error: string })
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

    // Legacy sync wrapper kept for compatibility
    function submitVaultPassword(kind, id, password) {
        const pw = String(password || "")
        if (pw.length === 0) return { ok: false, error: "ENTER A PASSWORD" }
        if (kind === "set") {
            Clipboard.lockWithPassword(id, pw)
            Notifs.notifySystem("VAULT", "ITEM LOCKED", "Saved forever in Favorites behind your password.", 1)
            return { ok: true, error: "" }
        }
        if (kind === "unlock") {
            if (Clipboard.unlockForSession(id, pw)) return { ok: true, error: "" }
            return { ok: false, error: "WRONG PASSWORD!" }
        }
        if (kind === "removelock") {
            if (Clipboard.removeLock(id, pw)) {
                Notifs.notifySystem("VAULT", "LOCK REMOVED", "Password protection removed.", 1)
                return { ok: true, error: "" }
            }
            return { ok: false, error: "WRONG PASSWORD!" }
        }
        return { ok: false, error: "UNKNOWN ACTION" }
    }
}
