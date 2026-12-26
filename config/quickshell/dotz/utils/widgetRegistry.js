.pragma library

// Schema-driven Widget Plugin Registry & Manifest for dotz.
// Replaces hardcoded `isCava` / `isMusic` / `isClock` branching across
// Depth.qml, DepthWidgetItem.qml, and DepthWidgetInspector.qml so future
// drop-in widget plugins can register via a single declarative manifest!

var _registry = {}

var _builtins = [
    {
        id: "clock",
        prefix: "clock",
        category: "time",
        label: "Clock",
        capabilities: { needsCava: false, needsMedia: false, lockAspect: true },
        inspectorSections: ["transform", "style", "clock", "depth"]
    },
    {
        id: "cava",
        prefix: "cava_",
        category: "audio",
        label: "Audio Visualizer",
        capabilities: { needsCava: true, needsMedia: false, lockAspect: false },
        inspectorSections: ["transform", "style", "cava", "depth"]
    },
    {
        id: "music",
        prefix: "music_",
        category: "media",
        label: "Now Playing",
        capabilities: { needsCava: false, needsMedia: true, lockAspect: false },
        inspectorSections: ["transform", "style", "music", "depth"]
    },
    {
        id: "text",
        prefix: "text_",
        category: "custom",
        label: "Text Label",
        capabilities: { needsCava: false, needsMedia: false, lockAspect: false },
        inspectorSections: ["transform", "style", "text", "depth"]
    },
    {
        id: "image",
        prefix: "image_",
        category: "custom",
        label: "Sticker / Image",
        capabilities: { needsCava: false, needsMedia: false, lockAspect: true },
        inspectorSections: ["transform", "image", "depth"]
    }
]

function _init() {
    for (var i = 0; i < _builtins.length; i++) {
        _registry[_builtins[i].id] = _builtins[i]
    }
}
_init()

function registerWidget(manifest) {
    if (!manifest || !manifest.id) return false
    var m = {
        id: String(manifest.id),
        prefix: manifest.prefix ? String(manifest.prefix) : String(manifest.id),
        category: manifest.category ? String(manifest.category) : "custom",
        label: manifest.label || manifest.name || String(manifest.id),
        capabilities: (manifest.capabilities && typeof manifest.capabilities === "object") ? manifest.capabilities : {},
        inspectorSections: Array.isArray(manifest.inspectorSections) ? manifest.inspectorSections : ["transform", "schema", "depth"],
        schema: Array.isArray(manifest.schema) ? manifest.schema : [],
        defaults: (manifest.defaults && typeof manifest.defaults === "object") ? manifest.defaults : {}
    }
    _registry[m.id] = m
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

function allManifests() {
    var out = []
    for (var k in _registry) out.push(_registry[k])
    return out
}

function metaFor(type) {
    var t = String(type || "clock")
    for (var k in _registry) {
        var m = _registry[k]
        if (m.id === t || (m.prefix && t.indexOf(m.prefix) === 0)) return m
    }
    return _registry["clock"]
}

function isKind(type, id) {
    var m = metaFor(type)
    return !!(m && m.id === id)
}

function schemaFor(type) {
    var m = metaFor(type)
    return (m && Array.isArray(m.schema)) ? m.schema : []
}

function defaultsFor(type) {
    var m = metaFor(type)
    var out = {}
    if (m && m.defaults) {
        for (var k in m.defaults) out[k] = m.defaults[k]
    }
    var sch = schemaFor(type)
    for (var i = 0; i < sch.length; i++) {
        var f = sch[i]
        if (f && f.key && out[f.key] === undefined && f.default !== undefined) {
            out[f.key] = f.default
        }
    }
    return out
}

function hasCapability(type, cap) {
    var m = metaFor(type)
    return !!(m && m.capabilities && m.capabilities[cap])
}

function inspectorSections(type) {
    var m = metaFor(type)
    return (m && Array.isArray(m.inspectorSections)) ? m.inspectorSections : ["transform", "style", "depth"]
}

function anyNeedsCapability(widgets, cap) {
    if (!Array.isArray(widgets)) return false
    for (var i = 0; i < widgets.length; i++) {
        var w = widgets[i]
        if (w && w.enabled && hasCapability(w.type, cap)) return true
    }
    return false
}
