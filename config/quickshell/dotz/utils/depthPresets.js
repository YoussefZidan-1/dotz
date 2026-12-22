.pragma library

// Built-in Depth Layer 2 widget preset plugins (Clocks, CAVA visualizers & Music players)
// plus color shading helpers. Keeps Depth.qml and UI components clean and extensible.

function clamp(v, lo, hi) {
    const n = Number(v)
    if (isNaN(n)) return lo
    return Math.max(lo, Math.min(hi, n))
}

function hexToRgb(hex) {
    const s = String(hex || "#FFFFFF").replace("#", "").trim()
    const full = s.length === 3
        ? (s[0] + s[0] + s[1] + s[1] + s[2] + s[2])
        : (s.length >= 6 ? s.slice(0, 6) : "FFFFFF")
    const n = parseInt(full, 16)
    if (isNaN(n)) return { r: 255, g: 255, b: 255 }
    return { r: (n >> 16) & 255, g: (n >> 8) & 255, b: n & 255 }
}

function rgbToHex(r, g, b) {
    const h = (x) => Math.max(0, Math.min(255, Math.round(x))).toString(16).padStart(2, "0").toUpperCase()
    return "#" + h(r) + h(g) + h(b)
}

function rgbToHsv(r, g, b) {
    r /= 255; g /= 255; b /= 255
    const mx = Math.max(r, g, b), mn = Math.min(r, g, b)
    const d = mx - mn
    let h = 0
    if (d !== 0) {
        if (mx === r) h = ((g - b) / d) % 6
        else if (mx === g) h = (b - r) / d + 2
        else h = (r - g) / d + 4
        h *= 60
        if (h < 0) h += 360
    }
    const s = mx === 0 ? 0 : d / mx
    return { h: h, s: s, v: mx }
}

function hsvToHex(h, s, v) {
    h = ((Number(h) % 360) + 360) % 360
    s = clamp(s, 0, 1)
    v = clamp(v, 0, 1)
    const c = v * s
    const x = c * (1 - Math.abs(((h / 60) % 2) - 1))
    const m = v - c
    let rp = 0, gp = 0, bp = 0
    if (h < 60) { rp = c; gp = x }
    else if (h < 120) { rp = x; gp = c }
    else if (h < 180) { gp = c; bp = x }
    else if (h < 240) { gp = x; bp = c }
    else if (h < 300) { rp = x; bp = c }
    else { rp = c; bp = x }
    return rgbToHex((rp + m) * 255, (gp + m) * 255, (bp + m) * 255)
}

/**
 * Derive a rich Sonic Mania-style 3D bottom shading color from any top hex color
 * (shifts slightly warmer/deeper & boosts saturation for authentic cutout pop!).
 */
function autoShadeHex(hex) {
    const c = hexToRgb(hex)
    const hsv = rgbToHsv(c.r, c.g, c.b)
    if (hsv.s < 0.12) {
        return rgbToHex(c.r * 0.62, c.g * 0.68, Math.min(255, c.b * 0.80))
    }
    const shiftedH = (hsv.h >= 35 && hsv.h <= 75) ? (hsv.h - 24) : (hsv.h + 14)
    return hsvToHex(shiftedH, Math.min(1, hsv.s * 1.18 + 0.08), Math.max(0.22, hsv.v * 0.68))
}

function autoShadowHex(hex) {
    const c = hexToRgb(hex)
    const hsv = rgbToHsv(c.r, c.g, c.b)
    return hsvToHex(hsv.h, Math.min(1, hsv.s * 0.85), Math.max(0.05, hsv.v * 0.18))
}

const CAVA_TYPES = ["cava_bars", "cava_mirror", "cava_radial", "cava_wave", "cava_horizon", "cava_blocks"]
const MUSIC_TYPES = ["music_card", "music_vinyl", "music_minimal", "music_deck"]

function isCavaType(type) {
    return CAVA_TYPES.indexOf(String(type || "")) !== -1
}

function isMusicType(type) {
    return MUSIC_TYPES.indexOf(String(type || "")) !== -1
}

function widgetCategory(w) {
    const t = w ? String(w.type || "full") : "full"
    if (isCavaType(t)) return "cava"
    if (isMusicType(t)) return "music"
    return "clocks"
}

function widgetNeedsCava(w) {
    if (!w || !w.enabled) return false
    if (isCavaType(w.type)) return true
    if (isMusicType(w.type) && !!w.showMiniEq) return true
    return false
}

function defaultWidget(overrides) {
    const base = {
        id: "w_" + Date.now() + "_" + Math.floor(Math.random() * 10000),
        name: "Full Clock",
        category: "clocks",
        type: "full",          // clocks: full/time/hour/stacked/arcade/badge/outline
                               // cava: cava_bars/cava_mirror/cava_radial/cava_wave/cava_horizon/cava_blocks
                               // music: music_card/music_vinyl/music_minimal/music_deck
        enabled: true,
        x: 0.50,
        y: 0.23,
        scale: 1.0,
        customWidth: 0,        // 0 = auto natural width; >0 = unlimited window-style resize width!
        customHeight: 0,       // 0 = auto natural height; >0 = unlimited window-style resize height!
        lockAspect: true,      // lock proportions on border drag (toggle via lock badge!)
        opacity: 0.96,
        fontSlot: "title",     // "title", "display", "logo", "mono", "zone"
        color: "#FFFFFF",
        secondaryColor: "#28D8FF",
        autoShade: true,
        shadeSteps: 2,
        shadeX: 2,
        shadeY: 3,
        letterSpacing: 3,
        rotation: 0,
        outlineColor: "#000000",
        outlineWidth: 3.0,
        shadowEnabled: true,
        shadowColor: "#000000",
        shadowBlur: 10,
        shadowOffsetX: 3,
        shadowOffsetY: 5,
        bgEnabled: false,
        bgColor: "#000000",
        bgOpacity: 0.55,
        bgRadius: 12,
        bgBlur: 0,
        bgPadding: 18,
        bgSlant: 0,
        showDate: true,
        morphDigits: true,

        // CAVA Visualizer settings
        barCount: 24,
        segments: 12,
        barGap: 4,
        segGap: 2,
        vizWidth: 520,
        vizHeight: 140,
        cavaColorMode: "mania",   // "mania", "rainbow", "dual", "solid"
        showPeaks: true,
        mirrorY: false,
        roundedBars: false,
        glowBars: false,
        sensitivity: 1.0,
        innerRadius: 48,          // used by cava_radial
        radialArt: false,         // show album art inside cava_radial core
        waveFill: true,           // filled area under cava_wave

        // Per-widget CAVA DSP & engine config (each widget acts independently!)
        cavaSmooth: 0.35,         // 0.0 (snappy) .. 0.92 (silky liquid)
        cavaGravity: 0.032,       // falloff speed per frame
        cavaNoiseGate: 0.0,       // 0.0 .. 0.30 silence cutoff
        cavaLowCut: 0.0,          // 0.0 .. 0.45 start of freq spectrum
        cavaHighCut: 1.0,         // 0.55 .. 1.0 end of freq spectrum
        cavaReverse: false,       // flip low/high frequencies left<->right
        cavaMirrorX: false,       // symmetric center-bass horizontal mirror
        cavaMonstercat: false,    // neighbor-smoothing envelope curve
        cavaChannels: "stereo",   // "stereo" or "mono"
        cavaFramerate: 60,        // target fps hint (also pushes to shared engine)
        cavaAutosens: true,       // shared cava engine autosens
        cavaEngineSens: 100,      // shared cava engine sensitivity %
        cavaEngineIntegral: 48,   // shared cava engine smoothing integral
        cavaEngineGravity: 140,   // shared cava engine gravity
        cavaNoiseReduction: 60,   // shared cava engine noise_reduction %
        cavaSource: "auto",       // shared cava pulse/pipewire source

        // Music Player settings
        showArt: true,
        showTitle: true,
        showArtist: true,
        showProgress: true,
        showControls: true,
        showMiniEq: true,
        spinArt: true,
        artShape: "square",       // "square", "circle", "vinyl"
        artSize: 78,
        hideWhenStopped: false
    }
    if (overrides && typeof overrides === "object") {
        const keys = Object.keys(overrides)
        for (let i = 0; i < keys.length; i++) base[keys[i]] = overrides[keys[i]]
    }
    base.category = widgetCategory(base)
    return base
}

function cloneWidget(w, extra) {
    const out = defaultWidget({})
    if (w && typeof w === "object") {
        const keys = Object.keys(w)
        for (let i = 0; i < keys.length; i++) out[keys[i]] = w[keys[i]]
    }
    if (extra && typeof extra === "object") {
        const ek = Object.keys(extra)
        for (let j = 0; j < ek.length; j++) out[ek[j]] = extra[ek[j]]
    }
    out.category = widgetCategory(out)
    return out
}

const BUILTIN_PRESETS = [
    // ======================= CLOCKS (7) =======================
    {
        id: "preset_full",
        category: "clocks",
        name: "Mania Full",
        desc: "Time + slanted date pill",
        type: "full",
        fontSlot: "title",
        x: 0.50, y: 0.23, scale: 1.0,
        color: "#FFFFFF", autoShade: true, outlineWidth: 3.0,
        shadowEnabled: true, shadowBlur: 10, shadowOffsetX: 3, shadowOffsetY: 5,
        bgEnabled: false, showDate: true, morphDigits: true
    },
    {
        id: "preset_time",
        category: "clocks",
        name: "Clean Time",
        desc: "Minimal giant digits only",
        type: "time",
        fontSlot: "display",
        x: 0.50, y: 0.22, scale: 1.05,
        color: "#F8E000", autoShade: true, outlineWidth: 3.2,
        shadowEnabled: true, shadowBlur: 8, shadowOffsetX: 4, shadowOffsetY: 5,
        bgEnabled: false, showDate: false, morphDigits: true
    },
    {
        id: "preset_hour",
        category: "clocks",
        name: "Giant Hour",
        desc: "Ultra-bold editorial hour",
        type: "hour",
        fontSlot: "title",
        x: 0.50, y: 0.24, scale: 1.1,
        color: "#FFFFFF", autoShade: true, outlineWidth: 3.5,
        shadowEnabled: true, shadowBlur: 14, shadowOffsetX: 5, shadowOffsetY: 7,
        bgEnabled: false, showDate: false, morphDigits: true
    },
    {
        id: "preset_stacked",
        category: "clocks",
        name: "Stacked HH/MM",
        desc: "Vertical poster clock",
        type: "stacked",
        fontSlot: "title",
        x: 0.18, y: 0.30, scale: 0.95,
        color: "#28D8FF", autoShade: true, outlineWidth: 3.2,
        shadowEnabled: true, shadowBlur: 12, shadowOffsetX: 4, shadowOffsetY: 6,
        bgEnabled: false, showDate: false, morphDigits: true
    },
    {
        id: "preset_arcade",
        category: "clocks",
        name: "Arcade LED",
        desc: "Crisp boxed retro digits",
        type: "arcade",
        fontSlot: "logo",
        x: 0.50, y: 0.16, scale: 0.9,
        color: "#F8E000", autoShade: true, outlineWidth: 2.0,
        shadowEnabled: true, shadowBlur: 0, shadowOffsetX: 4, shadowOffsetY: 4,
        bgEnabled: true, bgColor: "#001A94", bgOpacity: 0.72, bgRadius: 0, bgBlur: 4,
        showDate: true, morphDigits: true
    },
    {
        id: "preset_badge",
        category: "clocks",
        name: "Pill Badge",
        desc: "Compact time + date card",
        type: "badge",
        fontSlot: "display",
        x: 0.80, y: 0.16, scale: 0.95,
        color: "#FFFFFF", autoShade: false, outlineWidth: 1.8,
        shadowEnabled: true, shadowBlur: 12, shadowOffsetX: 0, shadowOffsetY: 4,
        bgEnabled: true, bgColor: "#0B1240", bgOpacity: 0.70, bgRadius: 14, bgBlur: 8,
        showDate: true, morphDigits: true
    },
    {
        id: "preset_outline",
        category: "clocks",
        name: "Outline Pro",
        desc: "High-contrast hollow look",
        type: "outline",
        fontSlot: "title",
        x: 0.50, y: 0.25, scale: 1.05,
        color: "#000000", autoShade: false, outlineColor: "#F8E000", outlineWidth: 4.0,
        shadowEnabled: true, shadowBlur: 12, shadowOffsetX: 3, shadowOffsetY: 4, shadowColor: "#C80800",
        bgEnabled: false, showDate: false, morphDigits: true
    },

    // ======================= CAVA VISUALIZERS (6) =======================
    {
        id: "preset_cava_bars",
        category: "cava",
        name: "Arcade EQ",
        desc: "Segmented LED spectrum",
        type: "cava_bars",
        x: 0.50, y: 0.84, scale: 1.0,
        vizWidth: 640, vizHeight: 130, barCount: 28, segments: 12, barGap: 4, segGap: 2,
        color: "#F8E000", secondaryColor: "#28D8FF", cavaColorMode: "mania",
        showPeaks: true, mirrorY: false, roundedBars: false, glowBars: false, sensitivity: 1.0,
        outlineWidth: 0, shadowEnabled: false, bgEnabled: false
    },
    {
        id: "preset_cava_mirror",
        category: "cava",
        name: "Mirror Wave",
        desc: "Symmetrical center bars",
        type: "cava_mirror",
        x: 0.50, y: 0.50, scale: 1.0,
        vizWidth: 680, vizHeight: 160, barCount: 28, segments: 14, barGap: 5, segGap: 2,
        color: "#28D8FF", secondaryColor: "#F8E000", cavaColorMode: "dual",
        showPeaks: true, mirrorY: true, roundedBars: true, glowBars: true, sensitivity: 1.15,
        outlineWidth: 0, shadowEnabled: false, bgEnabled: false
    },
    {
        id: "preset_cava_radial",
        category: "cava",
        name: "Sonic Ring EQ",
        desc: "360° halo + optional art",
        type: "cava_radial",
        x: 0.50, y: 0.42, scale: 1.0,
        vizWidth: 260, vizHeight: 260, barCount: 28, innerRadius: 68, barGap: 3,
        color: "#F8E000", secondaryColor: "#00A838", cavaColorMode: "rainbow",
        radialArt: true, showPeaks: true, glowBars: true, roundedBars: true, sensitivity: 1.15,
        outlineColor: "#000000", outlineWidth: 2, shadowEnabled: false, bgEnabled: false
    },
    {
        id: "preset_cava_wave",
        category: "cava",
        name: "Cyber Wave",
        desc: "Smooth filled audio wave",
        type: "cava_wave",
        x: 0.50, y: 0.80, scale: 1.0,
        vizWidth: 740, vizHeight: 140, barCount: 28,
        color: "#28D8FF", secondaryColor: "#D81800", cavaColorMode: "dual",
        waveFill: true, glowBars: true, mirrorY: false, sensitivity: 1.1,
        outlineColor: "#FFFFFF", outlineWidth: 2.5, shadowEnabled: false, bgEnabled: false
    },
    {
        id: "preset_cava_horizon",
        category: "cava",
        name: "Horizon Pulse",
        desc: "Minimal sky mirrored line",
        type: "cava_horizon",
        x: 0.50, y: 0.34, scale: 1.0,
        vizWidth: 760, vizHeight: 96, barCount: 28, barGap: 6,
        color: "#FFFFFF", secondaryColor: "#F8E000", cavaColorMode: "dual",
        mirrorY: true, roundedBars: true, glowBars: true, sensitivity: 1.2,
        outlineWidth: 0, shadowEnabled: false, bgEnabled: false
    },
    {
        id: "preset_cava_blocks",
        category: "cava",
        name: "Matrix Blocks",
        desc: "Chunky 16-bit outlined EQ",
        type: "cava_blocks",
        x: 0.50, y: 0.82, scale: 1.0,
        vizWidth: 540, vizHeight: 140, barCount: 18, segments: 8, barGap: 6, segGap: 4,
        color: "#F8E000", secondaryColor: "#D81800", cavaColorMode: "mania",
        showPeaks: true, mirrorY: false, sensitivity: 1.05,
        outlineColor: "#000000", outlineWidth: 2.0,
        bgEnabled: true, bgColor: "#000000", bgOpacity: 0.55, bgRadius: 0, bgSlant: 12, bgPadding: 18
    },

    // ======================= MUSIC PLAYERS (4) =======================
    {
        id: "preset_music_card",
        category: "music",
        name: "Now Playing",
        desc: "Mania slanted track card",
        type: "music_card",
        fontSlot: "display",
        x: 0.20, y: 0.80, scale: 1.0,
        color: "#F8E000", secondaryColor: "#28D8FF", cavaColorMode: "dual",
        showArt: true, showTitle: true, showArtist: true, showProgress: true, showControls: true, showMiniEq: true,
        artShape: "square", artSize: 74, barCount: 14, sensitivity: 1.0,
        bgEnabled: true, bgColor: "#000000", bgOpacity: 0.82, bgRadius: 0, bgSlant: 14, bgPadding: 16,
        outlineColor: "#000000", outlineWidth: 2, shadowEnabled: false
    },
    {
        id: "preset_music_vinyl",
        category: "music",
        name: "Spinning Vinyl",
        desc: "Rotating disc + track info",
        type: "music_vinyl",
        fontSlot: "display",
        x: 0.82, y: 0.74, scale: 1.0,
        color: "#F8E000", secondaryColor: "#D81800", cavaColorMode: "mania",
        showArt: true, showTitle: true, showArtist: true, showProgress: true, showControls: true, showMiniEq: true,
        spinArt: true, artShape: "vinyl", artSize: 108, barCount: 12, sensitivity: 1.0,
        bgEnabled: false, outlineColor: "#000000", outlineWidth: 2.5, shadowEnabled: true, shadowBlur: 12, shadowOffsetY: 5
    },
    {
        id: "preset_music_minimal",
        category: "music",
        name: "Track Banner",
        desc: "Giant 3D title behind art",
        type: "music_minimal",
        fontSlot: "title",
        x: 0.50, y: 0.20, scale: 1.0,
        color: "#FFFFFF", secondaryColor: "#F8E000", autoShade: true,
        showArt: false, showTitle: true, showArtist: true, showProgress: true, showControls: false, showMiniEq: false,
        outlineColor: "#000000", outlineWidth: 3.0, shadowEnabled: true, shadowBlur: 14, shadowOffsetX: 3, shadowOffsetY: 5,
        bgEnabled: false
    },
    {
        id: "preset_music_deck",
        category: "music",
        name: "Mini Deck",
        desc: "Art + controls + live EQ",
        type: "music_deck",
        fontSlot: "display",
        x: 0.50, y: 0.78, scale: 1.0,
        color: "#28D8FF", secondaryColor: "#F8E000", cavaColorMode: "mania",
        vizWidth: 420, vizHeight: 54, barCount: 24, segments: 8, barGap: 3, segGap: 2,
        showArt: true, showTitle: true, showArtist: true, showProgress: true, showControls: true, showMiniEq: true,
        showPeaks: true, artShape: "square", artSize: 82, sensitivity: 1.05,
        bgEnabled: true, bgColor: "#0B1240", bgOpacity: 0.80, bgRadius: 10, bgSlant: 0, bgPadding: 18,
        outlineColor: "#000000", outlineWidth: 2, shadowEnabled: false
    }
]
