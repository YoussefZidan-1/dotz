.pragma library

// Pure JS clipboard utilities: content-type detection, color parsing/conversion,
// secret pattern detection, code language labeling, and instant text transforms.
// Zero QtQuick/Quickshell imports — unit-tested directly in dotz-check.sh.

var TRACKING_PARAMS = {
    utm_source: 1, utm_medium: 1, utm_campaign: 1, utm_term: 1, utm_content: 1,
    utm_id: 1, fbclid: 1, gclid: 1, dclid: 1, msclkid: 1, igshid: 1,
    mc_cid: 1, mc_eid: 1, ref_src: 1, ref_url: 1, si: 1, spm: 1
};

function clampByte(n) {
    n = Math.round(Number(n) || 0);
    return n < 0 ? 0 : (n > 255 ? 255 : n);
}

function toHex2(n) {
    var s = clampByte(n).toString(16).toUpperCase();
    return s.length < 2 ? ("0" + s) : s;
}

function rgbToHsl(r, g, b) {
    r /= 255; g /= 255; b /= 255;
    var max = Math.max(r, g, b), min = Math.min(r, g, b);
    var h = 0, s = 0, l = (max + min) / 2;
    if (max !== min) {
        var d = max - min;
        s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
        if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
        else if (max === g) h = (b - r) / d + 2;
        else h = (r - g) / d + 4;
        h /= 6;
    }
    return {
        h: Math.round(h * 360),
        s: Math.round(s * 100),
        l: Math.round(l * 100)
    };
}

function hslToRgb(h, s, l) {
    h = ((Number(h) % 360) + 360) % 360 / 360;
    s = Math.max(0, Math.min(100, Number(s))) / 100;
    l = Math.max(0, Math.min(100, Number(l))) / 100;
    if (s === 0) {
        var v = Math.round(l * 255);
        return { r: v, g: v, b: v };
    }
    function hue2rgb(p, q, t) {
        if (t < 0) t += 1;
        if (t > 1) t -= 1;
        if (t < 1 / 6) return p + (q - p) * 6 * t;
        if (t < 1 / 2) return q;
        if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
        return p;
    }
    var q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    var p = 2 * l - q;
    return {
        r: Math.round(hue2rgb(p, q, h + 1 / 3) * 255),
        g: Math.round(hue2rgb(p, q, h) * 255),
        b: Math.round(hue2rgb(p, q, h - 1 / 3) * 255)
    };
}

/**
 * Parse a CSS color string (#RGB, #RRGGBB, #RRGGBBAA, rgb(), rgba(), hsl(), hsla()).
 * Returns normalized info object or null.
 */
function parseColor(raw) {
    var s = String(raw || "").trim();
    if (!s || s.length > 48) return null;
    var r = 0, g = 0, b = 0, a = 1;
    var m;

    if ((m = s.match(/^#([0-9a-f]{3})$/i))) {
        var h3 = m[1];
        r = parseInt(h3[0] + h3[0], 16);
        g = parseInt(h3[1] + h3[1], 16);
        b = parseInt(h3[2] + h3[2], 16);
    } else if ((m = s.match(/^#([0-9a-f]{4})$/i))) {
        var h4 = m[1];
        r = parseInt(h4[0] + h4[0], 16);
        g = parseInt(h4[1] + h4[1], 16);
        b = parseInt(h4[2] + h4[2], 16);
        a = parseInt(h4[3] + h4[3], 16) / 255;
    } else if ((m = s.match(/^#([0-9a-f]{6})$/i))) {
        var h6 = m[1];
        r = parseInt(h6.slice(0, 2), 16);
        g = parseInt(h6.slice(2, 4), 16);
        b = parseInt(h6.slice(4, 6), 16);
    } else if ((m = s.match(/^#([0-9a-f]{8})$/i))) {
        var h8 = m[1];
        r = parseInt(h8.slice(0, 2), 16);
        g = parseInt(h8.slice(2, 4), 16);
        b = parseInt(h8.slice(4, 6), 16);
        a = parseInt(h8.slice(6, 8), 16) / 255;
    } else if ((m = s.match(/^rgba?\(\s*(\d{1,3})\s*[,\s]\s*(\d{1,3})\s*[,\s]\s*(\d{1,3})(?:\s*[,\/]\s*([0-9.]+%?))?\s*\)$/i))) {
        r = Number(m[1]); g = Number(m[2]); b = Number(m[3]);
        if (r > 255 || g > 255 || b > 255) return null;
        if (m[4] !== undefined) {
            a = m[4].indexOf("%") >= 0 ? parseFloat(m[4]) / 100 : parseFloat(m[4]);
            if (isNaN(a) || a < 0 || a > 1) return null;
        }
    } else if ((m = s.match(/^hsla?\(\s*(-?\d+(?:\.\d+)?)\s*(?:deg)?\s*[,\s]\s*(\d+(?:\.\d+)?)%\s*[,\s]\s*(\d+(?:\.\d+)?)%(?:\s*[,\/]\s*([0-9.]+%?))?\s*\)$/i))) {
        var rgb = hslToRgb(parseFloat(m[1]), parseFloat(m[2]), parseFloat(m[3]));
        r = rgb.r; g = rgb.g; b = rgb.b;
        if (m[4] !== undefined) {
            a = m[4].indexOf("%") >= 0 ? parseFloat(m[4]) / 100 : parseFloat(m[4]);
            if (isNaN(a) || a < 0 || a > 1) return null;
        }
    } else {
        return null;
    }

    var hex = "#" + toHex2(r) + toHex2(g) + toHex2(b);
    var hex8 = hex + toHex2(a * 255);
    var hsl = rgbToHsl(r, g, b);
    var lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
    return {
        hex: hex,
        hex8: hex8,
        r: clampByte(r), g: clampByte(g), b: clampByte(b),
        a: Math.round(a * 100) / 100,
        rgb: "rgb(" + clampByte(r) + ", " + clampByte(g) + ", " + clampByte(b) + ")",
        rgba: "rgba(" + clampByte(r) + ", " + clampByte(g) + ", " + clampByte(b) + ", " + (Math.round(a * 100) / 100) + ")",
        hsl: "hsl(" + hsl.h + ", " + hsl.s + "%, " + hsl.l + "%)",
        luminance: Math.round(lum * 1000) / 1000,
        isLight: lum > 0.58
    };
}

function isUrl(s) {
    return /^(?:https?:\/\/|www\.)[^\s]+$/i.test(String(s || "").trim());
}

function isEmail(s) {
    return /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]{2,}$/.test(String(s || "").trim());
}

function isPath(s) {
    var t = String(s || "").trim();
    if (!t || t.indexOf("\n") >= 0 || t.length > 512) return false;
    return /^(?:\/[\w.\-@+~ ]+)+$/.test(t) || /^~\/[\w.\-@+~\/ ]+$/.test(t);
}

function isJsonText(s) {
    var t = String(s || "").trim();
    if (t.length < 2) return false;
    var first = t[0], last = t[t.length - 1];
    if (!((first === "{" && last === "}") || (first === "[" && last === "]"))) return false;
    try { JSON.parse(t); return true; } catch (e) { return false; }
}

function codeLanguage(raw) {
    var s = String(raw || "").trim();
    if (!s) return "";
    if (isJsonText(s)) return "JSON";
    if (/^diff --git|^@@\s+-\d+/m.test(s)) return "DIFF";
    if (/^(?:SELECT|INSERT|UPDATE|DELETE|CREATE|ALTER|DROP)\s+/i.test(s)) return "SQL";
    if (/^#!/m.test(s) || /^(?:sudo |cd |ls |git |pacman |yay |systemctl |docker |curl |grep |awk )/m.test(s)) return "SH";
    if (/^import\s+QtQuick|^pragma\s+Singleton/m.test(s)) return "QML";
    if (/^(?:def |class |from .+ import |import )/m.test(s) && /:\s*$/m.test(s)) return "PY";
    if (/\b(?:function|const|let|export default|import .+ from|=>)\b/.test(s)) return "JS/TS";
    if (/^#include\s+[<"]|\bint\s+main\s*\(/m.test(s)) return "C/C++";
    if (/^(?:fn |pub fn |let mut |impl |struct )/m.test(s)) return "RUST";
    if (/^(?:package |func )/m.test(s)) return "GO";
    if (/<(?:html|div|span|section|script|svg|link|meta)\b/i.test(s)) return "HTML";
    if (/^[.#a-z0-9_-]+\s*\{[^}]*:[^}]+;/im.test(s)) return "CSS";
    return "";
}

function isSensitiveText(raw) {
    var s = String(raw || "").trim();
    if (s.length < 16) return false;
    if (/-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----/.test(s)) return true;
    if (/\bsk-[A-Za-z0-9_-]{20,}\b/.test(s)) return true;
    if (/\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b/.test(s)) return true;
    if (/\bgithub_pat_[A-Za-z0-9_]{22,}\b/.test(s)) return true;
    if (/\bAKIA[0-9A-Z]{16}\b/.test(s)) return true;
    if (/\bxox[baprs]-[A-Za-z0-9-]{20,}\b/.test(s)) return true;
    if (/\bAIza[0-9A-Za-z_-]{32,}\b/.test(s)) return true;
    if (/\beyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\b/.test(s)) return true;
    if (/^Bearer\s+[A-Za-z0-9._-]{24,}$/i.test(s)) return true;
    return false;
}

/**
 * Classify a clipboard text payload into a rich display category.
 */
function detectType(raw) {
    var s = String(raw || "").trim();
    if (!s) return "text";
    if (isUrl(s)) return "url";
    if (parseColor(s) !== null) return "color";
    if (isEmail(s)) return "email";
    if (isPath(s)) return "path";
    if (isJsonText(s)) return "json";
    if (s.indexOf("\n") >= 0 && codeLanguage(s)) return "code";
    if (codeLanguage(s) === "SH" && s.length >= 6) return "code";
    return "text";
}

function statsFor(raw) {
    var s = String(raw || "");
    if (!s) return { chars: 0, words: 0, lines: 0 };
    var words = s.trim() ? s.trim().split(/\s+/).length : 0;
    var lines = s.split("\n").length;
    return { chars: s.length, words: words, lines: lines };
}

function formatBytes(bytes) {
    var b = Number(bytes) || 0;
    if (b < 1024) return b + " B";
    if (b < 1024 * 1024) return (b / 1024).toFixed(b < 10240 ? 1 : 0) + " KB";
    return (b / (1024 * 1024)).toFixed(1) + " MB";
}

function cleanTrackingUrl(raw) {
    var s = String(raw || "").trim();
    if (!isUrl(s)) return s;
    var hashIdx = s.indexOf("#");
    var hash = hashIdx >= 0 ? s.slice(hashIdx) : "";
    var base = hashIdx >= 0 ? s.slice(0, hashIdx) : s;
    var qIdx = base.indexOf("?");
    if (qIdx < 0) return s;
    var path = base.slice(0, qIdx);
    var query = base.slice(qIdx + 1);
    var kept = [];
    var parts = query.split("&");
    for (var i = 0; i < parts.length; i++) {
        var part = parts[i];
        if (!part) continue;
        var eq = part.indexOf("=");
        var key = (eq >= 0 ? part.slice(0, eq) : part).toLowerCase();
        if (!TRACKING_PARAMS[key] && key.indexOf("utm_") !== 0) kept.push(part);
    }
    return path + (kept.length > 0 ? ("?" + kept.join("&")) : "") + hash;
}

function utf8ToBase64(str) {
    var chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=";
    var encoded = unescape(encodeURIComponent(str));
    var out = "";
    var i = 0;
    while (i < encoded.length) {
        var c1 = encoded.charCodeAt(i++);
        var c2 = encoded.charCodeAt(i++);
        var c3 = encoded.charCodeAt(i++);
        var e1 = c1 >> 2;
        var e2 = ((c1 & 3) << 4) | (isNaN(c2) ? 0 : (c2 >> 4));
        var e3 = isNaN(c2) ? 64 : (((c2 & 15) << 2) | (isNaN(c3) ? 0 : (c3 >> 6)));
        var e4 = isNaN(c3) ? 64 : (c3 & 63);
        out += chars.charAt(e1) + chars.charAt(e2) + chars.charAt(e3) + chars.charAt(e4);
    }
    return out;
}

function base64ToUtf8(b64) {
    var chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=";
    var input = String(b64 || "").replace(/\s+/g, "");
    if (!input || !/^[A-Za-z0-9+/]+={0,2}$/.test(input)) return null;
    var out = "";
    var i = 0;
    while (i < input.length) {
        var e1 = chars.indexOf(input.charAt(i++));
        var e2 = chars.indexOf(input.charAt(i++));
        var e3 = chars.indexOf(input.charAt(i++));
        var e4 = chars.indexOf(input.charAt(i++));
        if (e1 < 0 || e2 < 0) return null;
        var c1 = (e1 << 2) | (e2 >> 4);
        out += String.fromCharCode(c1);
        if (e3 !== 64 && e3 >= 0) {
            var c2 = ((e2 & 15) << 4) | (e3 >> 2);
            out += String.fromCharCode(c2);
        }
        if (e4 !== 64 && e4 >= 0) {
            var c3 = ((e3 & 3) << 6) | e4;
            out += String.fromCharCode(c3);
        }
    }
    try {
        return decodeURIComponent(escape(out));
    } catch (e) {
        return null;
    }
}

/**
 * Pure deterministic text transform. Returns transformed string or null on failure.
 */
function transformText(kind, raw) {
    var s = String(raw || "");
    if (!s) return null;
    if (kind === "upper") return s.toUpperCase();
    if (kind === "lower") return s.toLowerCase();
    if (kind === "title") return s.toLowerCase().replace(/\b([a-z])/g, function(m) { return m.toUpperCase(); });
    if (kind === "trim") return s.trim().replace(/[ \t]+$/gm, "").replace(/\n{3,}/g, "\n\n");
    if (kind === "strip") return s.replace(/\s+/g, " ").trim();
    if (kind === "json_pretty") {
        try { return JSON.stringify(JSON.parse(s), null, 2); } catch (e) { return null; }
    }
    if (kind === "json_mini") {
        try { return JSON.stringify(JSON.parse(s)); } catch (e) { return null; }
    }
    if (kind === "url_encode") return encodeURIComponent(s);
    if (kind === "url_decode") {
        try { return decodeURIComponent(s); } catch (e) { return null; }
    }
    if (kind === "b64_encode") return utf8ToBase64(s);
    if (kind === "b64_decode") return base64ToUtf8(s);
    if (kind === "clean_url") return cleanTrackingUrl(s);
    return null;
}

function relativeTime(tsMs, nowMs) {
    var ts = Number(tsMs) || 0;
    if (ts <= 0) return "";
    var now = Number(nowMs) || Date.now();
    var diff = Math.max(0, Math.floor((now - ts) / 1000));
    if (diff < 45) return "JUST NOW";
    if (diff < 3600) return Math.floor(diff / 60) + "M AGO";
    if (diff < 86400) return Math.floor(diff / 3600) + "H AGO";
    var days = Math.floor(diff / 86400);
    if (days === 1) return "YESTERDAY";
    if (days < 7) return days + "D AGO";
    return Math.floor(days / 7) + "W AGO";
}
