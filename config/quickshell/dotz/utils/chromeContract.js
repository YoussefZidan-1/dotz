.pragma library

// Formal UI Chrome Contract for future multi-skin / plugin UI systems
// (e.g. Minecraft Classic / OreUI, Windows XP / 7, NieR, iOS / macOS,
// Material You, Nothing OS) so themes can swap geometry, elevation, icons,
// and chrome style without touching shell logic!

var DEFAULTS = {
    style: "mania",          // "mania" | "pixel" | "glass" | "flat" | "classic"
    slant: 14,               // parallelogram slant px (0 for crisp square/rounded UIs)
    radius: 0,               // corner radius px
    borderWidth: 3,          // frame border px
    shadowOffset: 6,         // hard offset shadow px (0 for soft/flat)
    shadowMode: "hard",      // "hard" | "soft" | "none"
    buttonStyle: "slanted",  // "slanted" | "bevel" | "pill" | "flat"
    headerStyle: "ribbon",   // "ribbon" | "titlebar" | "minimal"
    backdropStyle: "dim",    // "dim" | "blur" | "clear"
    usePixelIcons: true,     // 16-bit PixelIcon sprites vs vector/mono glyphs
    useCutoutText: true,     // 3D outline text vs clean flat text
    showRings: true,
    showStripes: false,
    checkerRail: false
}

function resolve(rawTheme) {
    var c = (rawTheme && rawTheme.chrome && typeof rawTheme.chrome === "object") ? rawTheme.chrome : {}
    var s = (rawTheme && rawTheme.shape && typeof rawTheme.shape === "object") ? rawTheme.shape : {}
    var fx = (rawTheme && rawTheme.fx && typeof rawTheme.fx === "object") ? rawTheme.fx : {}
    function pick(v, fb) { return (v !== undefined && v !== null) ? v : fb }
    return {
        style: String(pick(c.style, DEFAULTS.style)),
        slant: Number(pick(c.slant, pick(s.slantSmall, DEFAULTS.slant))),
        radius: Number(pick(c.radius, pick(s.radius, DEFAULTS.radius))),
        borderWidth: Number(pick(c.borderWidth, pick(s.outline, DEFAULTS.borderWidth))),
        shadowOffset: Number(pick(c.shadowOffset, pick(s.shadow, DEFAULTS.shadowOffset))),
        shadowMode: String(pick(c.shadowMode, DEFAULTS.shadowMode)),
        buttonStyle: String(pick(c.buttonStyle, DEFAULTS.buttonStyle)),
        headerStyle: String(pick(c.headerStyle, DEFAULTS.headerStyle)),
        backdropStyle: String(pick(c.backdropStyle, DEFAULTS.backdropStyle)),
        usePixelIcons: !!pick(c.usePixelIcons, DEFAULTS.usePixelIcons),
        useCutoutText: !!pick(c.useCutoutText, DEFAULTS.useCutoutText),
        showRings: !!pick(c.showRings, DEFAULTS.showRings),
        showStripes: !!pick(c.showStripes, pick(fx.stripes, DEFAULTS.showStripes)),
        checkerRail: !!pick(c.checkerRail, pick(fx.checkerRail, DEFAULTS.checkerRail))
    }
}
