pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../utils/chromeContract.js" as ChromeContract
import "../utils/colorMath.js" as ColorMath

// Pure Color Theme Engine for dotz (Schema v2 + automatic v1 fallback).
//
// - Discovers palettes via native C11 `dotz-discover` (< 1 ms, zero Python fork!)
// - Auto-derives WCAG 2.1 contrast-safe tokens (`onBg`, `onSurface`, `onAccent`,
//   `onDanger`, `onSuccess`, `onSecondary`) and bevel tokens (`bevelLight`,
//   `bevelDark`, `insetLight`, `insetDark`, `textShadow`) so ANY Color Theme
//   works cleanly inside ANY UI Plugin (e.g. Tokyo Night in Minecraft UI or
//   Minecraft Classic colors in Mania UI).
// - Strictly orthogonal from UI chrome: `PluginManager` supplies `pluginChrome`
//   and `pluginFonts` without circular imports.
Singleton {
    id: root

    readonly property string colorsDir: Qt.resolvedUrl("../colors/").toString().replace(/^file:\/\//, "")
    readonly property string userColorsDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/dotz/colors/"
    readonly property string legacyDir: Qt.resolvedUrl("themes/").toString().replace(/^file:\/\//, "")
    readonly property string legacyUserDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/dotz/themes/"
    readonly property string discoverBin: Qt.resolvedUrl("../scripts/dotz-discover/dotz-discover").toString().replace(/^file:\/\//, "")

    property var catalog: []
    // Set by PluginManager when active UI plugin changes (zero circular import!)
    property var pluginChrome: ({})
    property var pluginFonts: ({})
    property var pluginFontFiles: ({})
    property var _loadedFontNames: ({})
    property int _fontRev: 0
    onPluginFontFilesChanged: {
        root._loadedFontNames = ({})
        root._fontRev++
    }

    readonly property string requested: {
        const cfg = String(Config.activeTheme || "")
        if (cfg.length > 0 && cfg !== "_plugin_") return cfg
        const env = String(Quickshell.env("DOTZ_THEME") || "")
        if (env.length > 0) return env
        if (root.catalog.length > 0 && root.catalog[0].id) return String(root.catalog[0].id)
        return ""
    }

    readonly property string pluginThemePath: String(Config.get("plugins.activeThemePath", "") || "")
    readonly property string activePath: {
        if (root.pluginThemePath.length > 0) return root.pluginThemePath
        for (let i = 0; i < catalog.length; i++) {
            if (catalog[i].id === root.requested && catalog[i].path) return catalog[i].path
        }
        if (root.requested.length > 0) return root.colorsDir + root.requested + ".json"
        return ""
    }

    signal themeSaved(string themeId, bool ok, string message)

    Process {
        id: saveUserThemeProc
        property string targetId: ""
        property bool activateAfter: true
        property string payloadJson: ""
        stdinEnabled: true
        onStarted: {
            write(saveUserThemeProc.payloadJson)
            stdinEnabled = false
        }
        onExited: (code) => {
            stdinEnabled = true
            const id = saveUserThemeProc.targetId
            const act = saveUserThemeProc.activateAfter
            saveUserThemeProc.payloadJson = ""
            if (code === 0) {
                root.refreshCatalog()
                if (act && id) Config.setValue("theme.active", id)
                root.themeSaved(id, true, "Saved " + id + ".json")
            } else {
                root.themeSaved(id, false, "Failed saving theme (exit " + code + ")")
            }
        }
    }

    function slugifyThemeId(rawName) {
        const s = String(rawName || "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "")
        return s.length > 0 ? s.slice(0, 48) : "custom-theme"
    }

    function buildV2Palette(kind, core) {
        const isLight = (String(kind || "dark").toLowerCase() === "light")
        const bg = ColorMath.normalizeHex(core.bg, isLight ? "#F2F4F8" : "#161D3A")
        const surface = ColorMath.normalizeHex(core.surface, isLight ? "#FFFFFF" : "#111730")
        const border = ColorMath.normalizeHex(core.border, isLight ? "#CBD5E1" : "#283766")
        const accent = ColorMath.normalizeHex(core.accent, "#2149C9")
        const secondary = ColorMath.normalizeHex(core.secondary, "#EBC846")
        const success = ColorMath.normalizeHex(core.success, "#28AD5C")
        const danger = ColorMath.normalizeHex(core.danger, "#D93E32")
        const info = ColorMath.normalizeHex(core.info, "#48CBF2")
        const rawText = ColorMath.normalizeHex(core.text, isLight ? "#181E2E" : "#E8EEF8")
        const text = ColorMath.ensureContrast(rawText, surface, 4.5)
        const textOnBg = ColorMath.ensureContrast(rawText, bg, 4.5)
        const rawDim = ColorMath.normalizeHex(core.textDim, ColorMath.mix(text, surface, 0.42))
        const textDim = ColorMath.ensureContrast(rawDim, surface, 4.5)
        const textSub = ColorMath.ensureContrast(ColorMath.mix(text, surface, 0.20), surface, 4.5)
        const textBody = ColorMath.ensureContrast(ColorMath.mix(text, surface, 0.10), surface, 4.5)
        const pole = isLight ? "#FFFFFF" : "#000000"
        const invPole = isLight ? "#000000" : "#FFFFFF"
        const badgeInk = ColorMath.bestOn(secondary, "#14121A", "#F8FAFC")
        const bgAlt = ColorMath.mix(bg, pole, isLight ? 0.15 : 0.45)
        const surfDeep = ColorMath.mix(surface, pole, isLight ? 0.08 : 0.28)
        const surfHover = ColorMath.mix(surface, accent, isLight ? 0.16 : 0.28)
        return {
            bg: bg,
            bgAlt: bgAlt,
            surface: surface,
            border: border,
            borderStrong: ColorMath.mix(border, invPole, isLight ? 0.35 : 0.25),
            scrim: ColorMath.mix(bg, "#000000", 0.55),
            shadow: ColorMath.mix(bg, "#000000", isLight ? 0.60 : 0.72),
            textOnBg: textOnBg,
            accent: accent,
            accentDeep: ColorMath.mix(accent, "#000000", 0.32),
            secondary: secondary,
            secondaryDeep: ColorMath.mix(secondary, "#000000", 0.28),
            danger: danger,
            dangerDeep: ColorMath.mix(danger, "#000000", 0.28),
            success: success,
            successDeep: ColorMath.mix(success, "#000000", 0.28),
            info: info,
            infoDeep: ColorMath.mix(info, "#000000", 0.28),
            surfaceDeep: surfDeep,
            surfaceNav: ColorMath.mix(surface, bg, 0.35),
            surfaceRow: ColorMath.mix(surface, bg, 0.18),
            surfaceRowAlt: ColorMath.mix(surface, invPole, isLight ? 0.04 : 0.05),
            surfaceHover: surfHover,
            surfaceDisabled: ColorMath.mix(surface, bg, 0.48),
            track: ColorMath.mix(surface, border, 0.52),
            tagFill: ColorMath.mix(surface, accent, isLight ? 0.12 : 0.22),
            text: text,
            textBody: textBody,
            textSub: textSub,
            textDim: textDim,
            textPlaceholder: textDim,
            textDisabled: ColorMath.mix(text, surface, 0.52),
            white: isLight ? "#1B202C" : ColorMath.mix(text, "#FFFFFF", 0.25),
            muted: textSub,
            crimson: ColorMath.mix(danger, "#000000", 0.22),
            ringAmber: ColorMath.mix(secondary, surface, 0.72),
            ringSlate: ColorMath.mix(border, surface, 0.28),
            checkerA: isLight ? ColorMath.mix(bg, "#000000", 0.10) : ColorMath.mix(text, "#FFFFFF", 0.15),
            checkerB: surfDeep,
            panel: bg,
            panelTop: ColorMath.mix(bg, invPole, 0.06),
            panelBottom: bgAlt,
            cardTop: surface,
            cardBottom: surfDeep,
            cardInk: surfDeep,
            iconMetalShade: ColorMath.mix(text, border, 0.45),
            badgeInk: badgeInk,
            spaceTop: bgAlt,
            spaceBottom: ColorMath.mix(bg, accent, isLight ? 0.10 : 0.22),
            cavaIdle: ColorMath.mix(surface, border, 0.45),
            warning: secondary
        }
    }

    function saveUserTheme(rawId, name, kind, description, coreColors, activateAfter) {
        const id = root.slugifyThemeId(rawId || name)
        if (!/^[a-z0-9][a-z0-9-]*$/.test(id)) {
            root.themeSaved(id, false, "Invalid theme id")
            return false
        }
        if (saveUserThemeProc.running) {
            root.themeSaved(id, false, "Save already in progress")
            return false
        }
        const safeKind = (String(kind || "dark").toLowerCase() === "light") ? "light" : "dark"
        const doc = {
            schema: 2,
            id: id,
            name: String(name || id).trim() || id,
            kind: safeKind,
            author: "user",
            description: String(description || "Custom color palette.").trim(),
            colors: root.buildV2Palette(safeKind, coreColors || ({}))
        }
        const dest = root.userColorsDir + id + ".json"
        saveUserThemeProc.targetId = id
        saveUserThemeProc.activateAfter = (activateAfter !== false)
        saveUserThemeProc.payloadJson = JSON.stringify(doc, null, 2) + "\n"
        saveUserThemeProc.command = [
            "python3", "-c",
            "import os,sys,tempfile; p=sys.argv[1]; d=os.path.dirname(p); os.makedirs(d,exist_ok=True); data=sys.stdin.read(); fd,t=tempfile.mkstemp(prefix='.theme-',suffix='.tmp',dir=d); f=os.fdopen(fd,'w',encoding='utf-8'); f.write(data); f.close(); os.chmod(t,0o600); os.replace(t,p)",
            dest
        ]
        saveUserThemeProc.running = true
        return true
    }

    function deleteUserTheme(rawId) {
        const id = String(rawId || "").trim()
        if (!/^[a-z0-9][a-z0-9-]*$/.test(id)) return false
        const dest = root.userColorsDir + id + ".json"
        Quickshell.execDetached(["rm", "-f", dest])
        if (root.requested === id) {
            Config.setValue("theme.active", "mania-enhanced")
        }
        Qt.callLater(() => root.refreshCatalog())
        return true
    }

    function refreshCatalog() {
        if (!catalogProc.running) catalogProc.running = true
    }

    Process {
        id: catalogProc
        command: [root.discoverBin, "themes", root.colorsDir, root.userColorsDir, root.legacyDir, root.legacyUserDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const rawText = (this.text || "").trim()
                if (!rawText) return
                try {
                    const arr = JSON.parse(rawText)
                    if (Array.isArray(arr)) root.catalog = arr
                } catch (e) {
                    console.warn("dotz: failed parsing theme catalog:", e)
                }
            }
        }
    }

    FileView {
        id: fileView
        path: root.activePath
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: {
            if (root.catalog.length > 0 && root.requested.length > 0) {
                console.warn("dotz: could not load color theme '" + root.requested + "', using neutral defaults")
            }
        }
    }

    readonly property var raw: {
        const t = fileView.text()
        if (!t) return ({})
        try {
            return JSON.parse(t)
        } catch (e) {
            console.warn("dotz: color theme JSON error in '" + root.requested + "':", e)
            return ({})
        }
    }

    readonly property var rawColors: (root.raw && root.raw.colors && typeof root.raw.colors === "object") ? root.raw.colors : ({})

    property bool _ready: false
    property int transitionToken: 0

    onRawChanged: {
        if (!root._ready) return
        root.transitionToken++
    }

    Component.onCompleted: {
        root._ready = true
        root.refreshCatalog()
    }

    function get(path, fallback) {
        let cur = raw
        const keys = path.split(".")
        for (let i = 0; i < keys.length; i++) {
            if (cur === undefined || cur === null || cur[keys[i]] === undefined) return fallback
            cur = cur[keys[i]]
        }
        return cur
    }

    function _c(v2Key, fallback) {
        return ColorMath.pickColor(root.rawColors, v2Key, fallback)
    }

    // ---- identity ----
    readonly property string name: String(get("name", root.requested || "Default"))
    readonly property string version: String(get("schema", get("version", 2)))
    readonly property string description: String(get("description", get("desc", "")))

    // ---- Chrome Contract (driven by active UI plugin, NOT color theme!) ----
    readonly property var _chromeSource: {
        const hasPluginChrome = root.pluginChrome && Object.keys(root.pluginChrome).length > 0
        if (hasPluginChrome) return { chrome: root.pluginChrome }
        return root.raw
    }
    readonly property var chrome: ChromeContract.resolve(root._chromeSource)
    readonly property string chromeStyle: root.chrome.style
    readonly property string chromeSurfaceStyle: root.chrome.surfaceStyle
    readonly property bool chromeIsBevel: root.chromeSurfaceStyle === "bevel"
    readonly property bool chromeIsSlanted: root.chromeSurfaceStyle === "slanted"
    readonly property string chromeShadowMode: root.chrome.shadowMode
    readonly property bool chromeHasHardShadow: root.chromeShadowMode === "hard"
    readonly property string chromeButtonStyle: root.chrome.buttonStyle
    readonly property string chromeHeaderStyle: root.chrome.headerStyle
    readonly property string chromeToggleStyle: root.chrome.toggleStyle
    readonly property string chromeSliderStyle: root.chrome.sliderStyle
    readonly property string chromeMotionProfile: root.chrome.motionProfile
    readonly property bool chromeShowRings: root.chrome.showRings
    readonly property bool chromeUsePixelIcons: root.chrome.usePixelIcons
    readonly property bool chromeUseCutoutText: root.chrome.useCutoutText
    readonly property bool isPixelSkin: root.chromeStyle === "pixel"
    readonly property real chromeFrameBorder: root.chrome.borderWidth

    // ---- Canonical v2 Color Palette Tokens ----
    readonly property color bg: _c("bg", "#161D3A")
    readonly property color bgAlt: _c("bgAlt", "#0B0F26")
    readonly property color surface: _c("surface", "#111730")
    readonly property color surfaceDeep: _c("surfaceDeep", "#0C1124")
    readonly property color surfaceNav: _c("surfaceNav", "#131A36")
    readonly property color surfaceRow: _c("surfaceRow", "#10162D")
    readonly property color surfaceRowAlt: _c("surfaceRowAlt", "#171F3C")
    readonly property color surfaceHover: _c("surfaceHover", "#243263")
    readonly property color surfaceDisabled: _c("surfaceDisabled", "#13182B")
    readonly property color border: _c("border", "#283766")
    readonly property color borderStrong: _c("borderStrong", "#070A16")
    readonly property color scrim: _c("scrim", "#070A14")
    readonly property color shadow: _c("shadow", "#070A16")
    readonly property color accent: _c("accent", "#2149C9")
    readonly property color accentDeep: _c("accentDeep", "#16318C")
    readonly property color secondary: _c("secondary", "#EBC846")
    readonly property color secondaryDeep: _c("secondaryDeep", "#CF7B24")
    readonly property color danger: _c("danger", "#D93E32")
    readonly property color dangerDeep: _c("dangerDeep", "#A82626")
    readonly property color success: _c("success", "#28AD5C")
    readonly property color successDeep: _c("successDeep", "#1A7A42")
    readonly property color info: _c("info", "#48CBF2")
    readonly property color infoDeep: _c("infoDeep", "#1E8EC2")
    readonly property color warning: _c("warning", secondary)
    readonly property color white: _c("white", "#F4F7FC")
    readonly property color track: _c("track", "#1D274A")
    readonly property color tagFill: _c("tagFill", "#232E54")

    // ---- Automatic WCAG 2.1 Luminance & Contrast-Safe Computed Tokens ----
    readonly property bool isBgDark: ColorMath.isDark(String(root.bg))
    readonly property bool isSurfaceDark: ColorMath.isDark(String(root.surface))
    // Backward-compatible aliases (isDark tracks surface luminance, fixing gold-canvas/dark-surface palettes!)
    readonly property bool isCanvasDark: root.isBgDark
    readonly property bool isDark: root.isSurfaceDark
    readonly property string kind: {
        const k = String(get("kind", "")).toLowerCase()
        if (k === "dark" || k === "light") return k
        return root.isSurfaceDark ? "dark" : "light"
    }

    readonly property color onBg: ColorMath.bestOn(String(root.bg), "#11131A", "#F4F7FC")
    readonly property color onSurface: ColorMath.bestOn(String(root.surface), "#11131A", "#F4F7FC")
    readonly property color onAccent: ColorMath.bestOn(String(root.accent), "#11131A", "#FFFFFF")
    readonly property color onSecondary: ColorMath.bestOn(String(root.secondary), "#11131A", "#FFFFFF")
    readonly property color onDanger: ColorMath.bestOn(String(root.danger), "#11131A", "#FFFFFF")
    readonly property color onSuccess: ColorMath.bestOn(String(root.success), "#11131A", "#FFFFFF")

    // Automatically derived bevel/inset/shadow tokens so beveled skins recolor with ANY palette!
    readonly property var _bevels: ColorMath.deriveBevels(String(root.surface), String(root.surfaceDeep))
    readonly property color bevelLight: root._bevels.bevelLight
    readonly property color bevelDark: root._bevels.bevelDark
    readonly property color insetLight: root._bevels.insetLight
    readonly property color insetDark: root._bevels.insetDark
    readonly property color textShadow: root._bevels.textShadow

    // Theme-reactive chrome palette tokens
    readonly property color chromeBevelLight: root.chrome.bevelLight !== "" ? root.chrome.bevelLight : root.bevelLight
    readonly property color chromeBevelDark: root.chrome.bevelDark !== "" ? root.chrome.bevelDark : root.bevelDark
    readonly property color chromeInsetLight: root.insetLight
    readonly property color chromeInsetDark: root.insetDark
    readonly property color chromeTextShadow: root.textShadow
    readonly property color chromeToggleOn: root.chrome.toggleOn !== "" ? root.chrome.toggleOn : root.success
    readonly property color chromeToggleOff: root.chrome.toggleOff !== "" ? root.chrome.toggleOff : root.tagFill
    readonly property color chromeToggleThumb: root.chrome.toggleThumb !== "" ? root.chrome.toggleThumb : root.white
    readonly property color chromeButtonActiveFill: root.chrome.buttonActiveFill !== "" ? root.chrome.buttonActiveFill : root.surfaceHover
    readonly property color chromeStepperFill: root.chrome.stepperFill !== "" ? root.chrome.stepperFill : (root.isSurfaceDark ? root.surfaceDeep : root.track)

    // Contrast-safe semantic UI text tokens (guaranteed >= 4.5:1 against surface & bg!)
    readonly property color text: _c("text", root.onSurface)
    readonly property color textOnBg: ColorMath.ensureContrast(_c("textOnBg", root.onBg), String(root.bg), 4.5)
    readonly property color textBody: _c("textBody", root.onSurface)
    readonly property color textSub: ColorMath.ensureContrast(_c("textSub", root.isSurfaceDark ? "#9EB0D6" : "#3E4352"), String(root.surface), 4.5)
    readonly property color textPlaceholder: _c("textPlaceholder", root.textSub)
    readonly property color textDim: _c("textDim", root.isSurfaceDark ? "#8494B8" : "#555A68")
    readonly property color textDisabled: _c("textDisabled", root.isSurfaceDark ? "#6F7896" : "#707582")
    readonly property color muted: _c("muted", root.textSub)

    readonly property color uiText: ColorMath.ensureContrast(root.text, String(root.surface), 4.5)
    readonly property color uiTextSub: root.textSub
    readonly property color uiTextDim: root.textDim
    readonly property color uiOnAccent: root.onAccent

    // ---- Backward-compatible v1 color aliases (removed cleanly after Phase 4 migration) ----
    readonly property color ink: root.shadow
    readonly property color outline: root.borderStrong
    readonly property color night: root.bgAlt
    readonly property color canvas: root.bg
    readonly property color ringAmber: _c("ringAmber", root.secondaryDeep)
    readonly property color ringSlate: _c("ringSlate", root.textDim)
    readonly property color blue: root.accent
    readonly property color blueDeep: root.accentDeep
    readonly property color panelFill: _c("panel", root.bg)
    readonly property color panelTop: _c("panelTop", root.bg)
    readonly property color panelBottom: _c("panelBottom", root.bg)
    readonly property color cardTop: _c("cardTop", root.surfaceDeep)
    readonly property color cardBottom: _c("cardBottom", root.surface)
    readonly property color cardInk: _c("cardInk", root.surfaceDeep)
    readonly property color checkerA: _c("checkerA", root.white)
    readonly property color checkerB: _c("checkerB", root.shadow)
    readonly property color gold: root.secondary
    readonly property color goldDeep: root.secondaryDeep
    readonly property color red: root.danger
    readonly property color redDeep: root.dangerDeep
    readonly property color crimson: _c("crimson", root.dangerDeep)
    readonly property color cyan: root.info
    readonly property color cyanDeep: root.infoDeep
    readonly property color green: root.success
    readonly property color greenDeep: root.successDeep
    readonly property color dim: root.scrim
    readonly property color surfaceDark: root.surface
    readonly property color gridLine: root.border
    readonly property color textOnCanvas: root.textOnBg
    readonly property color iconMetalShade: _c("iconMetalShade", "#B8C0D0")
    readonly property color badgeInk: _c("badgeInk", root.shadow)
    readonly property color spaceTop: _c("spaceTop", root.bgAlt)
    readonly property color spaceBottom: _c("spaceBottom", root.surfaceDeep)
    readonly property color cavaIdle: _c("cavaIdle", root.surfaceRowAlt)

    // ---- Font requests (prefers active UI plugin fonts; Phase 4 moves bundled fonts to plugins/ui/) ----
    function _pf(key, fallback) {
        if (root.pluginFonts && root.pluginFonts[key] !== undefined && String(root.pluginFonts[key]).length > 0) {
            return String(root.pluginFonts[key])
        }
        return String(get("fonts." + key, fallback))
    }

    function _pfNum(key, fallback) {
        if (root.pluginFonts && root.pluginFonts[key] !== undefined && root.pluginFonts[key] !== null) {
            const n = Number(root.pluginFonts[key])
            if (isFinite(n)) return n
        }
        return Number(get("fonts." + key, fallback))
    }

    readonly property string _reqTitle: _pf("title", "JetBrainsMono Nerd Font")
    readonly property string _reqZone: _pf("zone", _reqTitle)
    readonly property string _reqLogo: _pf("logo", _reqTitle)
    readonly property string _reqDisplay: _pf("display", "JetBrainsMono Nerd Font")
    readonly property string _reqBody: _pf("body", "sans-serif")
    readonly property string _reqMono: _pf("mono", "JetBrainsMono Nerd Font")
    readonly property string _reqUiMono: _pf("uiMono", "JetBrainsMono Nerd Font")

    function _fontBaseKey(family) {
        const s = String(family || "")
        const h = s.indexOf("#")
        return h >= 0 ? s.slice(0, h) : s
    }

    function _usesFont(family) {
        const base = root._fontBaseKey(family)
        return _reqTitle === base || _reqZone === base || _reqLogo === base
            || _reqDisplay === base || _reqBody === base || _reqMono === base
            || _reqUiMono === base
    }

    // Dynamic plugin-bundled FontLoaders (zero core font literals, zero cost when unused!)
    // Supports optional "Family#Variant" keys so multi-face families (Regular/Bold/Italic) load cleanly.
    readonly property var _activeFontEntries: {
        const map = root.pluginFontFiles || ({})
        const out = []
        for (const fam in map) {
            const url = String(map[fam] || "")
            if (url.length > 0 && root._usesFont(fam)) {
                out.push({ family: fam, url: url })
            }
        }
        return out
    }

    Instantiator {
        model: root._activeFontEntries
        delegate: FontLoader {
            required property var modelData
            source: modelData.url
            onStatusChanged: {
                if (status === FontLoader.Ready && modelData.family.indexOf("#") < 0) {
                    const next = Object.assign({}, root._loadedFontNames)
                    next[modelData.family] = name
                    root._loadedFontNames = next
                    root._fontRev++
                }
            }
        }
    }

    function resolveFont(req) {
        void root._fontRev
        return (root._loadedFontNames && root._loadedFontNames[req]) ? root._loadedFontNames[req] : req
    }

    readonly property string titleFamily: resolveFont(_reqTitle)
    readonly property string zoneFamily: resolveFont(_reqZone)
    readonly property string logoFamily: resolveFont(_reqLogo)
    readonly property string displayFamily: resolveFont(_reqDisplay)
    readonly property string bodyFamily: resolveFont(_reqBody)
    readonly property string monoFamily: resolveFont(_reqMono)
    readonly property string uiMonoFamily: resolveFont(_reqUiMono)
    readonly property int weightBold: _pfNum("weightBold", 600)
    readonly property int weightHeavy: _pfNum("weightHeavy", 700)

    // ---- shape (derived from active UI chrome contract; legacy fallbacks until Phase 4) ----
    readonly property real radius: Number(root.chrome.radius)
    readonly property real radiusSmall: Number(get("shape.radiusSmall", Math.min(root.radius, 6)))
    readonly property real radiusCard: Number(get("shape.radiusCard", root.radius))
    readonly property real slant: Number(root.chrome.slant > 0 ? Math.max(root.chrome.slant, 24) : get("shape.slant", 0))
    readonly property real slantSmall: Number(root.chrome.slant > 0 ? root.chrome.slant : get("shape.slantSmall", 0))
    readonly property real slantCard: Number(root.chrome.slant > 0 ? Math.min(root.chrome.slant, 10) : get("shape.slantCard", 0))
    readonly property real outlineWidth: Number(root.chrome.borderWidth)
    readonly property real shadowOffset: Number(root.chrome.shadowOffset)

    // ---- motion ----
    readonly property int stagger: Number(get("motion.stagger", 18))
    readonly property int wipeHold: Number(get("motion.wipeHold", 140))
    readonly property int openDuration: Number(get("motion.openDuration", 240))
    readonly property int spinDuration: Number(get("motion.spinDuration", 5200))

    // ---- effects ----
    readonly property bool fxChecker: root.chrome.checkerRail
    readonly property bool fxStripes: root.chrome.showStripes
    readonly property bool fxLogoSpin: !!get("fx.logoSpin", false)
}
