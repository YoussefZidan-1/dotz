.pragma library

// Pure synchronous WCAG 2.1 color math & automatic token derivation for QML.
// Used directly by Theme.qml so color bindings stay instant with zero process forks.

function normalizeHex(input, fallback) {
    var s = String(input || "").trim()
    if (s.charAt(0) === "#") s = s.slice(1)
    if (s.length === 3 && /^[0-9a-fA-F]{3}$/.test(s)) {
        return ("#" + s[0] + s[0] + s[1] + s[1] + s[2] + s[2]).toUpperCase()
    }
    if (s.length === 6 && /^[0-9a-fA-F]{6}$/.test(s)) {
        return ("#" + s).toUpperCase()
    }
    if (s.length === 8 && /^[0-9a-fA-F]{8}$/.test(s)) {
        return ("#" + s.slice(2)).toUpperCase()
    }
    return fallback || "#000000"
}

function hexToRgb(hex) {
    var h = normalizeHex(hex, "#000000")
    return {
        r: parseInt(h.slice(1, 3), 16),
        g: parseInt(h.slice(3, 5), 16),
        b: parseInt(h.slice(5, 7), 16)
    }
}

function _chanHex(v) {
    var n = Math.max(0, Math.min(255, Math.round(v)))
    var s = n.toString(16).toUpperCase()
    return s.length < 2 ? "0" + s : s
}

function rgbToHex(r, g, b) {
    return "#" + _chanHex(r) + _chanHex(g) + _chanHex(b)
}

function _srgbToLinear(c) {
    var v = c / 255.0
    return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
}

function luminance(hex) {
    var rgb = hexToRgb(hex)
    return 0.2126 * _srgbToLinear(rgb.r)
        + 0.7152 * _srgbToLinear(rgb.g)
        + 0.0722 * _srgbToLinear(rgb.b)
}

function contrastRatio(hexA, hexB) {
    var la = luminance(hexA)
    var lb = luminance(hexB)
    var hi = Math.max(la, lb)
    var lo = Math.min(la, lb)
    return (hi + 0.05) / (lo + 0.05)
}

function isDark(hex) {
    return luminance(hex) < 0.179
}

function mix(hexA, hexB, t) {
    var a = hexToRgb(hexA)
    var b = hexToRgb(hexB)
    var k = Math.max(0, Math.min(1, Number(t) || 0))
    return rgbToHex(
        a.r + (b.r - a.r) * k,
        a.g + (b.g - a.g) * k,
        a.b + (b.b - a.b) * k
    )
}

function bestOn(bgHex, darkCandidate, lightCandidate) {
    var dark = normalizeHex(darkCandidate, "#11131A")
    var light = normalizeHex(lightCandidate, "#F8FAFF")
    var cd = contrastRatio(bgHex, dark)
    var cl = contrastRatio(bgHex, light)
    if (cd >= cl) {
        return cd >= 4.5 ? dark : (contrastRatio(bgHex, "#000000") >= contrastRatio(bgHex, "#FFFFFF") ? "#000000" : "#FFFFFF")
    }
    return cl >= 4.5 ? light : (contrastRatio(bgHex, "#FFFFFF") >= contrastRatio(bgHex, "#000000") ? "#FFFFFF" : "#000000")
}

// Guarantees a readable foreground against bgHex by shifting toward light/dark until >= minRatio
function ensureContrast(fgHex, bgHex, minRatio) {
    var target = minRatio || 4.5
    var fg = normalizeHex(fgHex, "#FFFFFF")
    if (contrastRatio(fg, bgHex) >= target) return fg
    var bgDark = isDark(bgHex)
    var pole = bgDark ? "#FFFFFF" : "#000000"
    for (var i = 1; i <= 10; i++) {
        var cand = mix(fg, pole, i * 0.1)
        if (contrastRatio(cand, bgHex) >= target) return cand
    }
    return pole
}

function deriveBevels(surfaceHex, surfaceDeepHex) {
    var dark = isDark(surfaceHex)
    return {
        bevelLight: mix(surfaceHex, "#FFFFFF", dark ? 0.24 : 0.72),
        bevelDark: mix(surfaceHex, "#000000", dark ? 0.60 : 0.45),
        insetLight: mix(surfaceDeepHex || surfaceHex, "#000000", dark ? 0.55 : 0.52),
        insetDark: mix(surfaceDeepHex || surfaceHex, "#FFFFFF", dark ? 0.22 : 0.78),
        textShadow: dark ? mix(surfaceHex, "#000000", 0.70) : mix(surfaceHex, "#000000", 0.68)
    }
}

// Legacy v1 -> canonical v2 color token alias map
var V1_COLOR_ALIASES = {
    bg: "canvas",
    bgAlt: "night",
    surface: "surfaceDark",
    border: "gridLine",
    borderStrong: "outline",
    scrim: "dim",
    shadow: "ink",
    textOnBg: "textOnCanvas",
    accent: "blue",
    accentDeep: "blueDeep",
    secondary: "gold",
    secondaryDeep: "goldDeep",
    danger: "red",
    dangerDeep: "redDeep",
    success: "green",
    successDeep: "greenDeep",
    info: "cyan",
    infoDeep: "cyanDeep",
    warning: "gold"
}

// Lookup a semantic color key from either v2 or legacy v1 colors object
function pickColor(colorsObj, v2Key, fallback) {
    if (!colorsObj || typeof colorsObj !== "object") return fallback
    if (colorsObj[v2Key] !== undefined && colorsObj[v2Key] !== null && String(colorsObj[v2Key]).length > 0) {
        return colorsObj[v2Key]
    }
    var legacy = V1_COLOR_ALIASES[v2Key]
    if (legacy && colorsObj[legacy] !== undefined && colorsObj[legacy] !== null && String(colorsObj[legacy]).length > 0) {
        return colorsObj[legacy]
    }
    return fallback
}
