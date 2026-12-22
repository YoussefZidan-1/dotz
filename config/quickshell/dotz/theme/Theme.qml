pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Theme token loader for dotz.
// A theme is a JSON file in theme/themes/<name>.json.
// Pick a theme with the DOTZ_THEME environment variable, for example:
//   DOTZ_THEME=mania qs -c dotz -d
Singleton {
    id: root

    readonly property string requested: Config.activeTheme || Quickshell.env("DOTZ_THEME") || "mania"
    readonly property string dir: Qt.resolvedUrl("themes/").toString().replace(/^file:\/\//, "")

    FileView {
        id: fileView
        path: root.dir + root.requested + ".json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: console.warn("dotz: could not load theme '" + root.requested + "', using Mania defaults")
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

    // ---- smooth single-driver global color morph (1 animation, 50 tokens, 0% idle CPU!) ----
    readonly property var _defaults: ({
        ink: "#000000", outline: "#000000", night: "#040424", canvas: "#F8D000",
        ringAmber: "#F0A800", ringSlate: "#88A0B8", blue: "#0028D8", blueDeep: "#001A94",
        panel: "#F8D000", panelTop: "#F8D000", panelBottom: "#F8D000",
        cardTop: "#000000", cardBottom: "#000000", cardInk: "#000000",
        tagFill: "#24262E", checkerA: "#FFFFFF", checkerB: "#000000",
        gold: "#F8E000", goldDeep: "#D86800", red: "#D81800", redDeep: "#C80800",
        crimson: "#C80800", cyan: "#28D8FF", cyanDeep: "#0088CC",
        green: "#00A838", greenDeep: "#007828", white: "#FFFFFF", text: "#FFFFFF",
        muted: "#D8E4FF", track: "#16182A", dim: "#000000",
        surfaceDark: "#0B1240", surfaceDeep: "#080C28", surfaceNav: "#11163A",
        surfaceRow: "#0B0D18", surfaceRowAlt: "#111424", surfaceHover: "#1E2864",
        surfaceDisabled: "#12131E", gridLine: "#1D2A62",
        textOnCanvas: "#000000", textBody: "#1B1B24", textSub: "#8EA0CC",
        textPlaceholder: "#8A98C4", textDim: "#7884A8", textDisabled: "#6F7896",
        iconMetalShade: "#B8C0D0", badgeInk: "#221010",
        spaceTop: "#0A0738", spaceBottom: "#120B4D", cavaIdle: "#181C34"
    })

    property bool _ready: false
    property var _fromPalette: ({})
    property var _toPalette: ({})
    property var _current: ({})
    property real _mix: 1.0
    property int transitionToken: 0
    readonly property bool transitioning: _mix < 1.0

    function _extractColors(src) {
        const out = ({})
        const cols = (src && src.colors) ? src.colors : ({})
        const keys = Object.keys(root._defaults)
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i]
            let v = cols[k]
            if (v === undefined && k === "textOnCanvas") v = cols.ink !== undefined ? cols.ink : root._defaults.ink
            if (v === undefined) v = root._defaults[k]
            out[k] = Qt.color(String(v))
        }
        return out
    }

    function _blendColor(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t)
    }

    function _c(key) {
        const to = root._toPalette[key] ?? Qt.color(root._defaults[key] ?? "#000000")
        if (root._mix >= 1.0 || !root._fromPalette[key]) return to
        return root._blendColor(root._fromPalette[key], to, root._mix)
    }

    function _snapshotCurrent() {
        const snap = ({})
        const keys = Object.keys(root._defaults)
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i]
            snap[k] = root._current[k] ?? root._toPalette[k] ?? Qt.color(root._defaults[k])
        }
        return snap
    }

    on_MixChanged: {
        if (!root._ready) return
        const cur = ({})
        const keys = Object.keys(root._defaults)
        const t = root._mix
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i]
            const to = root._toPalette[k] ?? Qt.color(root._defaults[k])
            const fr = root._fromPalette[k]
            cur[k] = (t >= 1.0 || !fr) ? to : root._blendColor(fr, to, t)
        }
        root._current = cur
    }

    onRawChanged: {
        const next = root._extractColors(root.raw)
        if (!root._ready) {
            root._fromPalette = next
            root._toPalette = next
            root._current = next
            root._mix = 1.0
            return
        }
        root._fromPalette = root._snapshotCurrent()
        root._toPalette = next
        root.transitionToken++
        if (Config.reducedMotion) {
            mixAnim.stop()
            root._mix = 1.0
            root._current = next
        } else {
            mixAnim.stop()
            root._mix = 0.0
            mixAnim.start()
        }
    }

    Component.onCompleted: {
        const init = root._extractColors(root.raw)
        root._fromPalette = init
        root._toPalette = init
        root._current = init
        root._mix = 1.0
        root._ready = true
    }

    NumberAnimation {
        id: mixAnim
        target: root
        property: "_mix"
        from: 0.0
        to: 1.0
        duration: 440
        easing.type: Easing.InOutCubic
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

    // ---- identity ----
    readonly property string name: get("name", "Mania")
    readonly property string version: String(get("version", 3))

    // ---- authentic Sonic Mania Main Menu palette (smoothly interpolated!) ----
    readonly property color ink: _c("ink")
    readonly property color outline: _c("outline")
    readonly property color night: _c("night")
    readonly property color canvas: _c("canvas")
    readonly property color ringAmber: _c("ringAmber")
    readonly property color ringSlate: _c("ringSlate")
    readonly property color blue: _c("blue")
    readonly property color blueDeep: _c("blueDeep")
    readonly property color panelFill: _c("panel")
    readonly property color panelTop: _c("panelTop")
    readonly property color panelBottom: _c("panelBottom")
    readonly property color cardTop: _c("cardTop")
    readonly property color cardBottom: _c("cardBottom")
    readonly property color cardInk: _c("cardInk")
    readonly property color tagFill: _c("tagFill")
    readonly property color checkerA: _c("checkerA")
    readonly property color checkerB: _c("checkerB")
    readonly property color gold: _c("gold")
    readonly property color goldDeep: _c("goldDeep")
    readonly property color red: _c("red")
    readonly property color redDeep: _c("redDeep")
    readonly property color crimson: _c("crimson")
    readonly property color cyan: _c("cyan")
    readonly property color cyanDeep: _c("cyanDeep")
    readonly property color green: _c("green")
    readonly property color greenDeep: _c("greenDeep")
    readonly property color white: _c("white")
    readonly property color text: _c("text")
    readonly property color muted: _c("muted")
    readonly property color track: _c("track")
    readonly property color dim: _c("dim")

    // ---- semantic surface, text & viewport tokens (for full JSON theming) ----
    readonly property color surfaceDark: _c("surfaceDark")
    readonly property color surfaceDeep: _c("surfaceDeep")
    readonly property color surfaceNav: _c("surfaceNav")
    readonly property color surfaceRow: _c("surfaceRow")
    readonly property color surfaceRowAlt: _c("surfaceRowAlt")
    readonly property color surfaceHover: _c("surfaceHover")
    readonly property color surfaceDisabled: _c("surfaceDisabled")
    readonly property color gridLine: _c("gridLine")
    readonly property color textOnCanvas: _c("textOnCanvas")
    readonly property color textBody: _c("textBody")
    readonly property color textSub: _c("textSub")
    readonly property color textPlaceholder: _c("textPlaceholder")
    readonly property color textDim: _c("textDim")
    readonly property color textDisabled: _c("textDisabled")
    readonly property color iconMetalShade: _c("iconMetalShade")
    readonly property color badgeInk: _c("badgeInk")
    readonly property color spaceTop: _c("spaceTop")
    readonly property color spaceBottom: _c("spaceBottom")
    readonly property color cavaIdle: _c("cavaIdle")

    // ---- bundled FontLoaders (works immediately even on hot reload without fc-cache) ----
    FontLoader { id: maniaMainLoader; source: Qt.resolvedUrl("fonts/sonic-mania.otf") }
    FontLoader { id: maniaEggTvLoader; source: Qt.resolvedUrl("fonts/sonic-mania-eggtvv.otf") }
    FontLoader { id: maniaZoneLoader; source: Qt.resolvedUrl("fonts/mania-zone-cardd.otf") }
    FontLoader { id: maniaLeadLoader; source: Qt.resolvedUrl("fonts/mania.ttf") }
    FontLoader { id: maniaSmallLoader; source: Qt.resolvedUrl("fonts/Mani.ttf") }

    function resolveFont(req) {
        if (req === "Sonic Mania EggTV" && maniaEggTvLoader.status === FontLoader.Ready) return maniaEggTvLoader.name
        if (req === "Mania Zone Card" && maniaZoneLoader.status === FontLoader.Ready) return maniaZoneLoader.name
        if (req === "Sonic Mania" && maniaMainLoader.status === FontLoader.Ready) return maniaMainLoader.name
        if (req === "Sonic Mania Leaderboard Font" && maniaLeadLoader.status === FontLoader.Ready) return maniaLeadLoader.name
        if (req === "Mania UISmallFont" && maniaSmallLoader.status === FontLoader.Ready) return maniaSmallLoader.name
        return req
    }

    // ---- fonts ----
    readonly property string titleFamily: resolveFont(get("fonts.title", "Sonic Mania EggTV"))
    readonly property string zoneFamily: resolveFont(get("fonts.zone", "Mania Zone Card"))
    readonly property string logoFamily: resolveFont(get("fonts.logo", "Sonic Mania"))
    readonly property string displayFamily: resolveFont(get("fonts.display", "Sonic Mania"))
    readonly property string bodyFamily: resolveFont(get("fonts.body", "Mania UISmallFont"))
    readonly property string monoFamily: resolveFont(get("fonts.mono", "Mania UISmallFont"))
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

    // ---- effects (no flashy white stripes in authentic Mania Menu) ----
    readonly property bool fxChecker: get("fx.checkerRail", false)
    readonly property bool fxStripes: get("fx.stripes", false)
    readonly property bool fxLogoSpin: get("fx.logoSpin", false)
}
