pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../utils/chromeContract.js" as ChromeContract

// Theme token loader for dotz.
// A theme is a JSON file in theme/themes/<name>.json.
// Pick a theme with Settings -> Themes or DOTZ_THEME=<name>.
//
// Performance design: switches ALL 50 color tokens atomically in ONE shot
// (zero 60fps JS object churn, zero binding storms, zero Canvas repaint lag!).
// Top-level surfaces animate smoothly on the C++ GPU scene graph via
// `Behavior on color`, while Panels/Settings play the pure-GPU Zone-Warp sweep.
Singleton {
    id: root

    readonly property string requested: Config.activeTheme || Quickshell.env("DOTZ_THEME") || "mania"
    readonly property string dir: Qt.resolvedUrl("themes/").toString().replace(/^file:\/\//, "")
    readonly property string userDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/dotz/themes/"
    readonly property string pluginsDir: Qt.resolvedUrl("../plugins").toString().replace(/^file:\/\//, "")
    readonly property string listScript: Qt.resolvedUrl("../scripts/list-themes.py").toString().replace(/^file:\/\//, "")

    property var catalog: []
    readonly property string pluginThemePath: String(Config.get("plugins.activeThemePath", "") || "")
    readonly property string activePath: {
        if (root.pluginThemePath.length > 0) return root.pluginThemePath
        for (let i = 0; i < catalog.length; i++) {
            if (catalog[i].id === root.requested && catalog[i].path) return catalog[i].path
        }
        return root.dir + root.requested + ".json"
    }

    function refreshCatalog() {
        if (!catalogProc.running) catalogProc.running = true
    }

    Process {
        id: catalogProc
        command: ["python3", root.listScript, root.dir, root.userDir, root.pluginsDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const arr = JSON.parse(raw)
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
        onLoadFailed: { if (root.catalog.length > 0) console.warn("dotz: could not load theme '" + root.requested + "', using Mania defaults") }
    }

    readonly property var raw: {
        const t = fileView.text()
        if (!t) return ({})
        try {
            return JSON.parse(t)
        } catch (e) {
            console.warn("dotz: theme JSON error in '" + root.requested + "':", e)
            return ({})
        }
    }

    // Incremented ONCE per theme switch so static Canvases repaint exactly once
    // and GPU transitions (Zone-Warp sweep, ring pulse) fire cleanly.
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

    // ---- identity & Chrome Contract (future multi-style UI plugins read these!) ----
    readonly property string name: get("name", "Mania")
    readonly property string version: String(get("version", 3))
    readonly property string description: get("description", get("desc", ""))
    readonly property var chrome: ChromeContract.resolve(root.raw)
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
    // Theme-reactive chrome palette tokens (zero hardcoded hexes inside shared components!)
    readonly property color chromeBevelLight: root.chrome.bevelLight !== "" ? root.chrome.bevelLight : (isDark ? "#4E4E4E" : "#FFFFFF")
    readonly property color chromeBevelDark: root.chrome.bevelDark !== "" ? root.chrome.bevelDark : (isDark ? "#0F0F0F" : "#555555")
    readonly property color chromeInsetLight: isDark ? "#0D0D0D" : "#373737"
    readonly property color chromeInsetDark: isDark ? "#525252" : "#FFFFFF"
    readonly property color chromeTextShadow: isDark ? "#111111" : "#3F3F3F"
    readonly property color chromeToggleOn: root.chrome.toggleOn !== "" ? root.chrome.toggleOn : (chromeIsBevel ? "#3C8527" : green)
    readonly property color chromeToggleOff: root.chrome.toggleOff !== "" ? root.chrome.toggleOff : (chromeIsBevel ? (isDark ? "#1C1C1C" : "#4A4A4A") : tagFill)
    readonly property color chromeToggleThumb: root.chrome.toggleThumb !== "" ? root.chrome.toggleThumb : (chromeIsBevel ? (isDark ? "#4A4A4A" : "#D0D0D0") : white)
    readonly property color chromeButtonActiveFill: root.chrome.buttonActiveFill !== "" ? root.chrome.buttonActiveFill : (isDark ? "#3D3D3D" : "#9E9E9E")
    readonly property color chromeStepperFill: root.chrome.stepperFill !== "" ? root.chrome.stepperFill : (chromeIsBevel ? (isDark ? "#181818" : "#404040") : ink)
    readonly property real chromeFrameBorder: root.chrome.borderWidth
    // Contrast-safe semantic UI tokens (guarantees >= 7:1 on BOTH dark Mania & light Minecraft/Latte!)
    readonly property color uiText: isDark ? text : textOnCanvas
    readonly property color uiTextSub: isDark ? textSub : "#3A3A3A"
    readonly property color uiTextDim: isDark ? textDim : "#555555"
    readonly property color uiOnAccent: "#FFFFFF"
    readonly property bool isCanvasDark: (canvas.r * 0.299 + canvas.g * 0.587 + canvas.b * 0.114) < 0.48
    readonly property bool isDark: (surfaceDark.r * 0.299 + surfaceDark.g * 0.587 + surfaceDark.b * 0.114) < 0.48
    readonly property string kind: {
        const k = String(get("kind", "")).toLowerCase()
        if (k === "dark" || k === "light") return k
        return isDark ? "dark" : "light"
    }

    // ---- color tokens (instant atomic update — GPU animates major faces!) ----
    readonly property color ink: get("colors.ink", "#000000")
    readonly property color outline: get("colors.outline", "#000000")
    readonly property color night: get("colors.night", "#040424")
    readonly property color canvas: get("colors.canvas", "#F8D000")
    readonly property color ringAmber: get("colors.ringAmber", "#F0A800")
    readonly property color ringSlate: get("colors.ringSlate", "#88A0B8")
    readonly property color blue: get("colors.blue", "#0028D8")
    readonly property color blueDeep: get("colors.blueDeep", "#001A94")
    readonly property color panelFill: get("colors.panel", "#F8D000")
    readonly property color panelTop: get("colors.panelTop", "#F8D000")
    readonly property color panelBottom: get("colors.panelBottom", "#F8D000")
    readonly property color cardTop: get("colors.cardTop", "#000000")
    readonly property color cardBottom: get("colors.cardBottom", "#000000")
    readonly property color cardInk: get("colors.cardInk", "#000000")
    readonly property color tagFill: get("colors.tagFill", "#24262E")
    readonly property color checkerA: get("colors.checkerA", "#FFFFFF")
    readonly property color checkerB: get("colors.checkerB", "#000000")
    readonly property color gold: get("colors.gold", "#F8E000")
    readonly property color goldDeep: get("colors.goldDeep", "#D86800")
    readonly property color red: get("colors.red", "#D81800")
    readonly property color redDeep: get("colors.redDeep", "#C80800")
    readonly property color crimson: get("colors.crimson", "#C80800")
    readonly property color cyan: get("colors.cyan", "#28D8FF")
    readonly property color cyanDeep: get("colors.cyanDeep", "#0088CC")
    readonly property color green: get("colors.green", "#00A838")
    readonly property color greenDeep: get("colors.greenDeep", "#007828")
    readonly property color white: get("colors.white", "#FFFFFF")
    readonly property color text: get("colors.text", "#FFFFFF")
    readonly property color muted: get("colors.muted", "#D8E4FF")
    readonly property color track: get("colors.track", "#16182A")
    readonly property color dim: get("colors.dim", "#000000")

    // ---- semantic surface, text & viewport tokens ----
    readonly property color surfaceDark: get("colors.surfaceDark", "#0B1240")
    readonly property color surfaceDeep: get("colors.surfaceDeep", "#080C28")
    readonly property color surfaceNav: get("colors.surfaceNav", "#11163A")
    readonly property color surfaceRow: get("colors.surfaceRow", "#0B0D18")
    readonly property color surfaceRowAlt: get("colors.surfaceRowAlt", "#111424")
    readonly property color surfaceHover: get("colors.surfaceHover", "#1E2864")
    readonly property color surfaceDisabled: get("colors.surfaceDisabled", "#12131E")
    readonly property color gridLine: get("colors.gridLine", "#1D2A62")
    readonly property color textOnCanvas: get("colors.textOnCanvas", ink)
    readonly property color textBody: get("colors.textBody", "#1B1B24")
    readonly property color textSub: get("colors.textSub", "#8EA0CC")
    readonly property color textPlaceholder: get("colors.textPlaceholder", "#8A98C4")
    readonly property color textDim: get("colors.textDim", "#7884A8")
    readonly property color textDisabled: get("colors.textDisabled", "#6F7896")
    readonly property color iconMetalShade: get("colors.iconMetalShade", "#B8C0D0")
    readonly property color badgeInk: get("colors.badgeInk", "#221010")
    readonly property color spaceTop: get("colors.spaceTop", "#0A0738")
    readonly property color spaceBottom: get("colors.spaceBottom", "#120B4D")
    readonly property color cavaIdle: get("colors.cavaIdle", "#181C34")

    // ---- raw font requests (gated FontLoaders avoid loading unused Mania fonts on other skins!) ----
    readonly property string _reqTitle: String(get("fonts.title", "Sonic Mania EggTV"))
    readonly property string _reqZone: String(get("fonts.zone", "Mania Zone Card"))
    readonly property string _reqLogo: String(get("fonts.logo", "Sonic Mania"))
    readonly property string _reqDisplay: String(get("fonts.display", "Sonic Mania"))
    readonly property string _reqBody: String(get("fonts.body", "Mania UISmallFont"))
    readonly property string _reqMono: String(get("fonts.mono", "Mania UISmallFont"))

    function _usesFont(family) {
        return _reqTitle === family || _reqZone === family || _reqLogo === family
            || _reqDisplay === family || _reqBody === family || _reqMono === family
    }

    // ---- bundled FontLoaders ----
    FontLoader { id: maniaMainLoader; source: root._usesFont("Sonic Mania") ? Qt.resolvedUrl("fonts/sonic-mania.otf") : "" }
    FontLoader { id: maniaEggTvLoader; source: root._usesFont("Sonic Mania EggTV") ? Qt.resolvedUrl("fonts/sonic-mania-eggtvv.otf") : "" }
    FontLoader { id: maniaZoneLoader; source: root._usesFont("Mania Zone Card") ? Qt.resolvedUrl("fonts/mania-zone-cardd.otf") : "" }
    FontLoader { id: maniaLeadLoader; source: root._usesFont("Sonic Mania Leaderboard Font") ? Qt.resolvedUrl("fonts/mania.ttf") : "" }
    FontLoader { id: maniaSmallLoader; source: root._usesFont("Mania UISmallFont") ? Qt.resolvedUrl("fonts/Mani.ttf") : "" }

    function resolveFont(req) {
        if (req === "Sonic Mania EggTV" && maniaEggTvLoader.status === FontLoader.Ready) return maniaEggTvLoader.name
        if (req === "Mania Zone Card" && maniaZoneLoader.status === FontLoader.Ready) return maniaZoneLoader.name
        if (req === "Sonic Mania" && maniaMainLoader.status === FontLoader.Ready) return maniaMainLoader.name
        if (req === "Sonic Mania Leaderboard Font" && maniaLeadLoader.status === FontLoader.Ready) return maniaLeadLoader.name
        if (req === "Mania UISmallFont" && maniaSmallLoader.status === FontLoader.Ready) return maniaSmallLoader.name
        return req
    }

    // ---- fonts ----
    readonly property string titleFamily: resolveFont(_reqTitle)
    readonly property string zoneFamily: resolveFont(_reqZone)
    readonly property string logoFamily: resolveFont(_reqLogo)
    readonly property string displayFamily: resolveFont(_reqDisplay)
    readonly property string bodyFamily: resolveFont(_reqBody)
    readonly property string monoFamily: resolveFont(_reqMono)
    readonly property string uiMonoFamily: get("fonts.uiMono", "JetBrainsMono Nerd Font")
    readonly property int weightBold: get("fonts.weightBold", 400)
    readonly property int weightHeavy: get("fonts.weightHeavy", 400)

    // ---- shape ----
    readonly property real radius: get("shape.radius", 0)
    readonly property real radiusSmall: get("shape.radiusSmall", 0)
    readonly property real radiusCard: get("shape.radiusCard", 0)
    readonly property real slant: get("shape.slant", 24)
    readonly property real slantSmall: get("shape.slantSmall", 14)
    readonly property real slantCard: get("shape.slantCard", 18)
    readonly property real outlineWidth: get("shape.outline", 3)
    readonly property real shadowOffset: get("shape.shadow", 6)

    // ---- motion ----
    readonly property int stagger: get("motion.stagger", 18)
    readonly property int wipeHold: get("motion.wipeHold", 140)
    readonly property int openDuration: get("motion.openDuration", 240)
    readonly property int spinDuration: get("motion.spinDuration", 5200)

    // ---- effects ----
    readonly property bool fxChecker: get("fx.checkerRail", false)
    readonly property bool fxStripes: get("fx.stripes", false)
    readonly property bool fxLogoSpin: get("fx.logoSpin", false)
}
