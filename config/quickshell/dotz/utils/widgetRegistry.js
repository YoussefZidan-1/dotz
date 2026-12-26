.pragma library

// Schema-Driven Widget Registry & Manifest Engine (v2) for dotz.
//
// SINGLE source of truth for ALL desktop/depth widgets — built-ins (`clock`,
// `cava`, `music`, `text`, `image`) and drop-in plugins (`plugins/widgets/*`).
//
// Provides:
//   - Declarative capabilities (needsCava, needsMedia, directResize, interactive, ...)
//   - Minimal per-type defaults (NO 100-field flat object polluted across widget types!)
//   - Typed inspector schema (`toggle`, `slider`, `choice`, `color`, `text`)
//   - Conditional field visibility (`visibleWhen`)
//   - Manifest validation (`validate(manifest)`)
//   - Runtime value normalization & clamping (`normalize(widget, manifest?)`)
//   - Sparse persistence diffs (`diffFromDefaults(widget)`)
//
// Layering rule: pure deterministic JS — ZERO QtQuick/Quickshell imports.

var BASE_DEFAULTS = {
    name: "Widget",
    enabled: true,
    x: 0.50,
    y: 0.25,
    scale: 1.0,
    customWidth: 0,
    customHeight: 0,
    lockAspect: true,
    opacity: 0.96,
    rotation: 0,
    color: "#FFFFFF",
    shadowEnabled: false,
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
    bgSlant: 0
}

var VALID_FIELD_TYPES = {
    toggle: true,
    slider: true,
    choice: true,
    color: true,
    text: true,
    divider: true
}

var _registry = {}
var _typeIndex = {}

var _builtins = [
    {
        id: "clock",
        prefix: "clock",
        types: ["full", "time", "hour", "stacked", "arcade", "badge", "outline"],
        category: "clocks",
        label: "Clock",
        shortLabel: "CLOCK",
        accentToken: "gold",
        renderer: "builtin:clock",
        capabilities: {
            needsCava: false,
            needsMedia: false,
            lockAspect: true,
            directResize: false,
            interactive: false,
            hasFont: true,
            hasSecondaryColor: false,
            hasOutline: true,
            hasAutoShade: true,
            hasShadow: true,
            hasBg: true,
            hitZ: 100,
            defaultWidth: 420,
            defaultHeight: 180,
            previewScale: 0.52
        },
        inspectorSections: ["transform", "colors", "clock", "shadow", "bg"],
        defaults: {
            name: "Full Clock",
            type: "full",
            y: 0.23,
            fontSlot: "title",
            color: "#FFFFFF",
            autoShade: true,
            shadeSteps: 2,
            shadeX: 2,
            shadeY: 3,
            letterSpacing: 3,
            outlineColor: "#000000",
            outlineWidth: 3.0,
            shadowEnabled: true,
            showDate: true,
            morphDigits: true
        },
        schema: [
            { key: "showDate", type: "toggle", label: "Show Date", default: true },
            { key: "morphDigits", type: "toggle", label: "Morph Digits", default: true },
            { key: "letterSpacing", type: "slider", label: "Letter Spacing", min: -2, max: 18, step: 1, suffix: "px", default: 3 }
        ]
    },
    {
        id: "cava",
        prefix: "cava_",
        types: ["cava_bars", "cava_mirror", "cava_radial", "cava_wave", "cava_horizon", "cava_blocks"],
        category: "cava",
        label: "Audio Visualizer",
        shortLabel: "CAVA",
        accentToken: "cyan",
        renderer: "builtin:cava",
        capabilities: {
            needsCava: true,
            needsMedia: false,
            lockAspect: false,
            directResize: true,
            interactive: false,
            hasFont: false,
            hasSecondaryColor: true,
            hasOutline: true,
            hasAutoShade: false,
            hasShadow: true,
            hasBg: true,
            hitZ: 100,
            defaultWidth: 560,
            defaultHeight: 132,
            previewScale: 0.26
        },
        typeOverrides: {
            cava_radial: { defaultWidth: 260, defaultHeight: 260, previewScale: 0.25 }
        },
        inspectorSections: ["transform", "colors", "cava", "shadow", "bg"],
        defaults: {
            name: "Arcade EQ",
            type: "cava_bars",
            y: 0.84,
            lockAspect: false,
            color: "#F8E000",
            secondaryColor: "#28D8FF",
            outlineColor: "#000000",
            outlineWidth: 0,
            vizWidth: 520,
            vizHeight: 140,
            barCount: 24,
            segments: 12,
            barGap: 4,
            segGap: 2,
            cavaColorMode: "mania",
            showPeaks: true,
            mirrorY: false,
            roundedBars: false,
            glowBars: false,
            sensitivity: 1.0,
            innerRadius: 48,
            radialArt: false,
            waveFill: true,
            cavaSmooth: 0.35,
            cavaGravity: 0.032,
            cavaNoiseGate: 0.0,
            cavaLowCut: 0.0,
            cavaHighCut: 1.0,
            cavaReverse: false,
            cavaMirrorX: false,
            cavaMonstercat: false,
            cavaChannels: "stereo",
            cavaFramerate: 60
        },
        schema: []
    },
    {
        id: "music",
        prefix: "music_",
        types: ["music_card", "music_vinyl", "music_minimal", "music_deck"],
        category: "music",
        label: "Now Playing",
        shortLabel: "MUSIC",
        accentToken: "green",
        renderer: "builtin:music",
        capabilities: {
            needsCava: false,
            needsMedia: true,
            lockAspect: true,
            directResize: false,
            interactive: true,
            hasFont: true,
            hasSecondaryColor: true,
            hasOutline: true,
            hasAutoShade: false,
            hasShadow: true,
            hasBg: true,
            hitZ: 5,
            defaultWidth: 380,
            defaultHeight: 120,
            previewScale: 0.42
        },
        inspectorSections: ["transform", "colors", "music", "shadow", "bg"],
        defaults: {
            name: "Now Playing",
            type: "music_card",
            x: 0.20,
            y: 0.80,
            fontSlot: "display",
            color: "#F8E000",
            secondaryColor: "#28D8FF",
            outlineColor: "#000000",
            outlineWidth: 2.0,
            cavaColorMode: "dual",
            barCount: 14,
            segments: 8,
            barGap: 3,
            segGap: 2,
            sensitivity: 1.0,
            showPeaks: true,
            showArt: true,
            showTitle: true,
            showArtist: true,
            showProgress: true,
            showControls: true,
            showMiniEq: true,
            spinArt: true,
            artShape: "square",
            artSize: 78,
            hideWhenStopped: false,
            cavaSmooth: 0.35,
            cavaGravity: 0.032,
            cavaNoiseGate: 0.0,
            cavaLowCut: 0.0,
            cavaHighCut: 1.0,
            cavaReverse: false,
            cavaMirrorX: false,
            cavaMonstercat: false,
            cavaFramerate: 60
        },
        schema: []
    },
    {
        id: "text",
        prefix: "text_",
        types: ["text_label"],
        category: "custom",
        label: "Text Label",
        shortLabel: "TEXT",
        accentToken: "blue",
        renderer: "builtin:text",
        capabilities: {
            needsCava: false,
            needsMedia: false,
            lockAspect: true,
            directResize: false,
            interactive: false,
            hasFont: true,
            hasSecondaryColor: false,
            hasOutline: false,
            hasAutoShade: false,
            hasShadow: true,
            hasBg: true,
            hitZ: 100,
            defaultWidth: 220,
            defaultHeight: 64,
            previewScale: 0.55
        },
        inspectorSections: ["transform", "colors", "schema", "shadow", "bg"],
        defaults: {
            name: "Text Label",
            type: "text_label",
            fontSlot: "display",
            text: "dotz",
            fontSize: 44,
            color: "#FFFFFF"
        },
        schema: [
            { key: "text", type: "text", label: "Text", default: "dotz", placeholder: "Enter label..." },
            { key: "fontSize", type: "slider", label: "Font Size", min: 14, max: 180, step: 2, suffix: "px", default: 44 }
        ]
    },
    {
        id: "image",
        prefix: "image_",
        types: ["image_sticker"],
        category: "custom",
        label: "Sticker / Image",
        shortLabel: "IMAGE",
        accentToken: "gold",
        renderer: "builtin:image",
        capabilities: {
            needsCava: false,
            needsMedia: false,
            lockAspect: true,
            directResize: false,
            interactive: false,
            hasFont: false,
            hasSecondaryColor: false,
            hasOutline: false,
            hasAutoShade: false,
            hasShadow: true,
            hasBg: true,
            hitZ: 100,
            defaultWidth: 160,
            defaultHeight: 160,
            previewScale: 0.50
        },
        inspectorSections: ["transform", "schema", "shadow", "bg"],
        defaults: {
            name: "Sticker",
            type: "image_sticker",
            imagePath: "",
            imageSize: 160
        },
        schema: [
            { key: "imagePath", type: "text", label: "Image Path", default: "", placeholder: "/path/to/sticker.png" },
            { key: "imageSize", type: "slider", label: "Size", min: 48, max: 640, step: 4, suffix: "px", default: 160 }
        ]
    }
]

function _cloneObj(o) {
    var out = {}
    if (!o || typeof o !== "object") return out
    var keys = Object.keys(o)
    for (var i = 0; i < keys.length; i++) out[keys[i]] = o[keys[i]]
    return out
}

function _isHexColor(v) {
    return typeof v === "string" && /^#[0-9a-fA-F]{3,8}$/.test(v.trim())
}

function validate(manifest) {
    var errors = []
    var warnings = []
    if (!manifest || typeof manifest !== "object") {
        return { ok: false, errors: ["manifest must be an object"], warnings: warnings }
    }
    if (!manifest.id || typeof manifest.id !== "string" || !/^[a-z0-9][a-z0-9_-]*$/i.test(manifest.id)) {
        errors.push("missing or invalid manifest.id")
    }
    var renderer = manifest.renderer ? String(manifest.renderer) : (manifest.entry ? "plugin" : "")
    if (renderer === "plugin" && (!manifest.entry || typeof manifest.entry !== "string")) {
        errors.push("plugin manifest requires entry QML path")
    }
    var schema = Array.isArray(manifest.schema) ? manifest.schema : []
    var seenKeys = {}
    for (var i = 0; i < schema.length; i++) {
        var f = schema[i]
        if (!f || typeof f !== "object") { errors.push("schema[" + i + "] must be an object"); continue }
        var ft = String(f.type || "")
        if (!VALID_FIELD_TYPES[ft]) { errors.push("schema[" + i + "] unknown type '" + ft + "'"); continue }
        if (ft === "divider") continue
        if (!f.key || typeof f.key !== "string") { errors.push("schema[" + i + "] missing key"); continue }
        if (seenKeys[f.key]) warnings.push("duplicate schema key '" + f.key + "'")
        seenKeys[f.key] = true
        if (ft === "slider") {
            var mn = f.min !== undefined ? Number(f.min) : 0
            var mx = f.max !== undefined ? Number(f.max) : 100
            if (isNaN(mn) || isNaN(mx) || mx <= mn) errors.push("schema[" + i + "] ('" + f.key + "') invalid slider range")
        }
        if (ft === "choice") {
            if (!Array.isArray(f.choices) || f.choices.length === 0) errors.push("schema[" + i + "] ('" + f.key + "') choices must be a non-empty array")
        }
        if (ft === "color" && f.default !== undefined && !_isHexColor(f.default)) {
            warnings.push("schema[" + i + "] ('" + f.key + "') default is not a hex color")
        }
    }
    return { ok: errors.length === 0, errors: errors, warnings: warnings }
}

function _buildNormalizedManifest(raw) {
    var entry = raw.entry ? String(raw.entry) : ""
    var id = String(raw.id)
    var caps = _cloneObj({
        needsCava: false,
        needsMedia: false,
        lockAspect: true,
        directResize: false,
        interactive: false,
        hasFont: false,
        hasSecondaryColor: false,
        hasOutline: false,
        hasAutoShade: false,
        hasShadow: true,
        hasBg: true,
        hitZ: 100,
        defaultWidth: 260,
        defaultHeight: 120,
        previewScale: 0.45
    })
    if (raw.capabilities && typeof raw.capabilities === "object") {
        var cks = Object.keys(raw.capabilities)
        for (var c = 0; c < cks.length; c++) caps[cks[c]] = raw.capabilities[cks[c]]
    }
    var m = {
        id: id,
        prefix: raw.prefix ? String(raw.prefix) : id,
        types: Array.isArray(raw.types) ? raw.types.slice() : [id],
        category: raw.category ? String(raw.category) : (entry ? "plugins" : "custom"),
        label: String(raw.label || raw.name || id),
        shortLabel: String(raw.shortLabel || raw.name || id).toUpperCase(),
        desc: String(raw.desc || raw.description || ""),
        accentToken: String(raw.accentToken || (entry ? "cyan" : "gold")),
        renderer: raw.renderer ? String(raw.renderer) : (entry ? "plugin" : ("builtin:" + id)),
        entry: entry,
        capabilities: caps,
        typeOverrides: (raw.typeOverrides && typeof raw.typeOverrides === "object") ? _cloneObj(raw.typeOverrides) : {},
        inspectorSections: Array.isArray(raw.inspectorSections) ? raw.inspectorSections.slice() : ["transform", "colors", "schema", "shadow", "bg"],
        defaults: (raw.defaults && typeof raw.defaults === "object") ? _cloneObj(raw.defaults) : {},
        schema: Array.isArray(raw.schema) ? raw.schema.slice() : []
    }
    return m
}

function registerWidget(manifest) {
    var v = validate(manifest)
    if (!v.ok) return false
    var m = _buildNormalizedManifest(manifest)
    _registry[m.id] = m
    for (var i = 0; i < m.types.length; i++) {
        _typeIndex[String(m.types[i])] = m.id
    }
    return true
}

function unregisterWidget(id) {
    var k = String(id || "")
    var m = _registry[k]
    if (!m) return false
    for (var i = 0; i < m.types.length; i++) {
        if (_typeIndex[String(m.types[i])] === k) delete _typeIndex[String(m.types[i])]
    }
    delete _registry[k]
    return true
}

function registerMany(list) {
    if (!Array.isArray(list)) return 0
    var count = 0
    for (var i = 0; i < list.length; i++) {
        if (registerWidget(list[i])) count++
    }
    return count
}

function reset() {
    _registry = {}
    _typeIndex = {}
    for (var i = 0; i < _builtins.length; i++) registerWidget(_builtins[i])
}
reset()

function allManifests() {
    var out = []
    var keys = Object.keys(_registry)
    for (var i = 0; i < keys.length; i++) out.push(_registry[keys[i]])
    return out
}

function pluginManifests() {
    var out = []
    var keys = Object.keys(_registry)
    for (var i = 0; i < keys.length; i++) {
        if (_registry[keys[i]].renderer === "plugin") out.push(_registry[keys[i]])
    }
    return out
}

function metaFor(type) {
    var t = String(type || "full")
    if (_typeIndex[t] && _registry[_typeIndex[t]]) return _registry[_typeIndex[t]]
    if (_registry[t]) return _registry[t]
    var keys = Object.keys(_registry)
    for (var i = 0; i < keys.length; i++) {
        var m = _registry[keys[i]]
        if (m.prefix && t.indexOf(m.prefix) === 0) return m
    }
    return _registry["clock"]
}

function isKind(type, id) {
    var m = metaFor(type)
    return !!(m && m.id === id)
}

function rendererFor(type) {
    var m = metaFor(type)
    return m ? m.renderer : "builtin:clock"
}

function categoryFor(type) {
    var m = metaFor(type)
    return m ? m.category : "clocks"
}

function hasCapability(type, cap) {
    var m = metaFor(type)
    return !!(m && m.capabilities && m.capabilities[cap])
}

function _typeOverride(type, key) {
    var m = metaFor(type)
    if (!m || !m.typeOverrides) return undefined
    var ov = m.typeOverrides[String(type || "")]
    return (ov && ov[key] !== undefined) ? ov[key] : undefined
}

function defaultSizeFor(type) {
    var m = metaFor(type)
    var w = _typeOverride(type, "defaultWidth")
    var h = _typeOverride(type, "defaultHeight")
    return {
        width: w !== undefined ? Number(w) : Number((m && m.capabilities && m.capabilities.defaultWidth) || 260),
        height: h !== undefined ? Number(h) : Number((m && m.capabilities && m.capabilities.defaultHeight) || 120)
    }
}

function previewScaleFor(type) {
    var ov = _typeOverride(type, "previewScale")
    if (ov !== undefined) return Number(ov)
    var m = metaFor(type)
    return Number((m && m.capabilities && m.capabilities.previewScale) || 0.45)
}

function hitZFor(type) {
    var m = metaFor(type)
    return Number((m && m.capabilities && m.capabilities.hitZ) || 100)
}

function accentTokenFor(type) {
    var m = metaFor(type)
    return String((m && m.accentToken) || "gold")
}

function knobTitleFor(type) {
    var m = metaFor(type)
    return String((m && m.shortLabel) || "WIDGET") + " KNOB"
}

function inspectorSections(type) {
    var m = metaFor(type)
    return (m && Array.isArray(m.inspectorSections)) ? m.inspectorSections.slice() : ["transform", "colors", "shadow", "bg"]
}

function schemaFor(type) {
    var m = metaFor(type)
    return (m && Array.isArray(m.schema)) ? m.schema.slice() : []
}

function defaultsFor(type) {
    var m = metaFor(type)
    var out = _cloneObj(BASE_DEFAULTS)
    if (m && m.defaults) {
        var dks = Object.keys(m.defaults)
        for (var d = 0; d < dks.length; d++) out[dks[d]] = m.defaults[dks[d]]
    }
    var sch = schemaFor(type)
    for (var i = 0; i < sch.length; i++) {
        var f = sch[i]
        if (f && f.key && out[f.key] === undefined && f.default !== undefined) {
            out[f.key] = f.default
        }
    }
    if (m && m.category) out.category = m.category
    return out
}

function evalCondition(cond, widget) {
    if (!cond) return true
    if (Array.isArray(cond)) {
        for (var a = 0; a < cond.length; a++) {
            if (!evalCondition(cond[a], widget)) return false
        }
        return true
    }
    if (typeof cond !== "object") return true
    var w = widget || {}
    var keys = Object.keys(cond)
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i]
        var rule = cond[k]
        var actual = w[k]
        if (rule !== null && typeof rule === "object" && !Array.isArray(rule)) {
            if (rule.eq !== undefined && actual !== rule.eq) return false
            if (rule.neq !== undefined && actual === rule.neq) return false
            if (rule.gt !== undefined && !(Number(actual) > Number(rule.gt))) return false
            if (rule.lt !== undefined && !(Number(actual) < Number(rule.lt))) return false
            if (Array.isArray(rule["in"]) && rule["in"].indexOf(actual) < 0) return false
        } else if (Array.isArray(rule)) {
            if (rule.indexOf(actual) < 0) return false
        } else {
            if (actual !== rule) return false
        }
    }
    return true
}

function normalize(raw, manifestOpt) {
    var t = (raw && raw.type) ? String(raw.type) : (manifestOpt ? String(manifestOpt.id) : "full")
    var m = manifestOpt || metaFor(t)
    var out = defaultsFor(m ? (raw && raw.type ? raw.type : m.id) : t)
    if (raw && typeof raw === "object") {
        var rks = Object.keys(raw)
        for (var r = 0; r < rks.length; r++) out[rks[r]] = raw[rks[r]]
    }
    if (!out.type) out.type = (m && m.defaults && m.defaults.type) ? m.defaults.type : t
    out.category = m ? m.category : categoryFor(out.type)

    // Clamp & coerce declared schema fields
    var sch = (m && Array.isArray(m.schema)) ? m.schema : []
    for (var i = 0; i < sch.length; i++) {
        var f = sch[i]
        if (!f || !f.key || f.type === "divider") continue
        var v = out[f.key]
        if (f.type === "toggle") {
            out[f.key] = !!v
        } else if (f.type === "slider") {
            var num = Number(v)
            if (isNaN(num)) num = f.default !== undefined ? Number(f.default) : 0
            if (f.min !== undefined && num < Number(f.min)) num = Number(f.min)
            if (f.max !== undefined && num > Number(f.max)) num = Number(f.max)
            out[f.key] = num
        } else if (f.type === "choice" && Array.isArray(f.choices) && f.choices.length > 0) {
            var valid = []
            for (var c = 0; c < f.choices.length; c++) {
                valid.push(typeof f.choices[c] === "object" ? String(f.choices[c].id) : String(f.choices[c]))
            }
            if (valid.indexOf(String(v)) < 0) {
                out[f.key] = f.default !== undefined ? String(f.default) : valid[0]
            } else {
                out[f.key] = String(v)
            }
        } else if (f.type === "color") {
            if (!_isHexColor(v)) out[f.key] = _isHexColor(f.default) ? f.default : "#FFFFFF"
        } else if (f.type === "text") {
            out[f.key] = v !== undefined && v !== null ? String(v) : (f.default !== undefined ? String(f.default) : "")
        }
    }
    return out
}

function diffFromDefaults(widget) {
    if (!widget || typeof widget !== "object") return {}
    var defs = defaultsFor(widget.type)
    var out = { id: widget.id, type: widget.type }
    var keys = Object.keys(widget)
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i]
        if (k === "id" || k === "type") continue
        if (defs[k] === undefined || JSON.stringify(widget[k]) !== JSON.stringify(defs[k])) {
            out[k] = widget[k]
        }
    }
    return out
}

function anyNeedsCapability(widgets, cap) {
    if (!Array.isArray(widgets)) return false
    for (var i = 0; i < widgets.length; i++) {
        var w = widgets[i]
        if (w && w.enabled && hasCapability(w.type, cap)) return true
    }
    return false
}
