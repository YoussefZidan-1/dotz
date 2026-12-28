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
    if (/\bglpat-[A-Za-z0-9_-]{20,}\b/.test(s)) return true;
    if (/\bnpm_[A-Za-z0-9]{20,}\b/.test(s)) return true;
    if (/\bhf_[A-Za-z0-9]{20,}\b/.test(s)) return true;
    if (/\bAKIA[0-9A-Z]{16}\b/.test(s)) return true;
    if (/\bxox[baprs]-[A-Za-z0-9-]{20,}\b/.test(s)) return true;
    if (/\bAIza[0-9A-Za-z_-]{32,}\b/.test(s)) return true;
    if (/\beyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\b/.test(s)) return true;
    if (/^Bearer\s+[A-Za-z0-9._-]{24,}$/i.test(s)) return true;
    if (/^(?:postgres(?:ql)?|mysql|mongodb(?:\+srv)?|redis):\/\/[^:\s/]+:[^@\s]+@/i.test(s)) return true;
    return false;
}

function base64UrlDecode(seg) {
    var s = String(seg || "").replace(/-/g, "+").replace(/_/g, "/");
    while (s.length % 4 !== 0) s += "=";
    return base64ToUtf8(s);
}

function decodeJwt(raw) {
    var s = String(raw || "").trim();
    var m = s.match(/^(eyJ[A-Za-z0-9_-]+)\.([A-Za-z0-9_-]+)\.([A-Za-z0-9_-]*)$/);
    if (!m) return null;
    try {
        var hStr = base64UrlDecode(m[1]);
        var pStr = base64UrlDecode(m[2]);
        if (!hStr || !pStr) return null;
        var header = JSON.parse(hStr);
        var payload = JSON.parse(pStr);
        var exp = (payload && typeof payload.exp === "number") ? payload.exp * 1000 : 0;
        var expired = exp > 0 ? (Date.now() > exp) : false;
        var expText = "";
        if (exp > 0) {
            var diffSec = Math.round((exp - Date.now()) / 1000);
            var absS = Math.abs(diffSec);
            var h = Math.floor(absS / 3600);
            var min = Math.floor((absS % 3600) / 60);
            var span = h > 24 ? (Math.floor(h / 24) + "d") : (h > 0 ? (h + "h " + min + "m") : (min + "m"));
            expText = expired ? ("EXPIRED " + span + " AGO") : ("EXPIRES IN " + span);
        }
        return {
            header: header,
            payload: payload,
            headerJson: JSON.stringify(header, null, 2),
            payloadJson: JSON.stringify(payload, null, 2),
            alg: String((header && header.alg) || ""),
            hasExp: exp > 0,
            expired: expired,
            expText: expText
        };
    } catch (e) {
        return null;
    }
}

function parseEpoch(raw, nowMs) {
    var s = String(raw || "").trim();
    if (!/^\d{10}(?:\d{3})?$/.test(s)) return null;
    var num = Number(s);
    var ms = s.length === 13 ? num : num * 1000;
    if (!isFinite(ms) || ms < 946684800000 || ms > 4102444800000) return null;
    var d = new Date(ms);
    var now = Number(nowMs) || Date.now();
    var diffSec = Math.round((ms - now) / 1000);
    var abs = Math.abs(diffSec);
    var rel;
    if (abs < 60) rel = "now";
    else if (abs < 3600) rel = Math.floor(abs / 60) + "m";
    else if (abs < 86400) rel = Math.floor(abs / 3600) + "h " + Math.floor((abs % 3600) / 60) + "m";
    else rel = Math.floor(abs / 86400) + "d";
    var relText = abs < 60 ? "JUST NOW" : (diffSec > 0 ? ("IN " + rel) : (rel + " AGO"));
    return {
        ms: ms,
        isMs: s.length === 13,
        iso: d.toISOString(),
        local: d.toLocaleString(),
        relative: relText
    };
}

function parseQueryParams(raw) {
    var s = String(raw || "").trim();
    if (!isUrl(s)) return [];
    var hashIdx = s.indexOf("#");
    var base = hashIdx >= 0 ? s.slice(0, hashIdx) : s;
    var qIdx = base.indexOf("?");
    if (qIdx < 0) return [];
    var q = base.slice(qIdx + 1);
    var out = [];
    var parts = q.split("&");
    for (var i = 0; i < parts.length; i++) {
        if (!parts[i]) continue;
        var eq = parts[i].indexOf("=");
        var key = eq >= 0 ? parts[i].slice(0, eq) : parts[i];
        var val = eq >= 0 ? parts[i].slice(eq + 1) : "";
        var kl = key.toLowerCase();
        var tracker = !!(TRACKING_PARAMS[kl] || kl.indexOf("utm_") === 0);
        out.push({ key: key, val: val, raw: parts[i], tracking: tracker });
    }
    return out;
}

function buildUrlWithoutParams(raw, skipKeys) {
    var s = String(raw || "").trim();
    if (!isUrl(s)) return s;
    var skip = skipKeys || {};
    var hashIdx = s.indexOf("#");
    var hash = hashIdx >= 0 ? s.slice(hashIdx) : "";
    var base = hashIdx >= 0 ? s.slice(0, hashIdx) : s;
    var qIdx = base.indexOf("?");
    if (qIdx < 0) return s;
    var path = base.slice(0, qIdx);
    var parts = base.slice(qIdx + 1).split("&");
    var kept = [];
    for (var i = 0; i < parts.length; i++) {
        if (!parts[i]) continue;
        var eq = parts[i].indexOf("=");
        var key = eq >= 0 ? parts[i].slice(0, eq) : parts[i];
        if (!skip[key]) kept.push(parts[i]);
    }
    return path + (kept.length > 0 ? ("?" + kept.join("&")) : "") + hash;
}

function sortLines(s) {
    return String(s || "").split("\n").sort(function(a, b) { return a.localeCompare(b); }).join("\n");
}

function dedupeLines(s) {
    var lines = String(s || "").split("\n");
    var seen = {};
    var out = [];
    for (var i = 0; i < lines.length; i++) {
        if (!seen[lines[i]]) {
            seen[lines[i]] = true;
            out.push(lines[i]);
        }
    }
    return out.join("\n");
}

function stripMarkdown(s) {
    return String(s || "")
        .replace(/```[\s\S]*?```/g, function(m) { return m.replace(/```[^\n]*\n?|```/g, ""); })
        .replace(/`([^`]+)`/g, "$1")
        .replace(/!\[([^\]]*)\]\([^)]+\)/g, "$1")
        .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
        .replace(/^#{1,6}\s+/gm, "")
        .replace(/\*\*([^*]+)\*\*/g, "$1")
        .replace(/__([^_]+)__/g, "$1")
        .replace(/\*([^*]+)\*/g, "$1")
        .replace(/_([^_]+)_/g, "$1")
        .replace(/^>\s?/gm, "")
        .trim();
}

function computeLineDiff(aRaw, bRaw) {
    var a = String(aRaw || "").split("\n").slice(0, 120);
    var b = String(bRaw || "").split("\n").slice(0, 120);
    var m = a.length, n = b.length;
    var dp = new Array(m + 1);
    for (var i = 0; i <= m; i++) {
        dp[i] = new Array(n + 1);
        for (var j = 0; j <= n; j++) dp[i][j] = 0;
    }
    for (var r = m - 1; r >= 0; r--) {
        for (var c = n - 1; c >= 0; c--) {
            dp[r][c] = (a[r] === b[c]) ? (dp[r + 1][c + 1] + 1) : Math.max(dp[r + 1][c], dp[r][c + 1]);
        }
    }
    var out = [];
    var x = 0, y = 0;
    while (x < m && y < n) {
        if (a[x] === b[y]) {
            out.push({ op: "eq", text: a[x] }); x++; y++;
        } else if (dp[x + 1][y] >= dp[x][y + 1]) {
            out.push({ op: "del", text: a[x] }); x++;
        } else {
            out.push({ op: "add", text: b[y] }); y++;
        }
    }
    while (x < m) { out.push({ op: "del", text: a[x++] }); }
    while (y < n) { out.push({ op: "add", text: b[y++] }); }
    return out;
}

function _lin(c) {
    var v = c / 255;
    return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
}

function _wcagRatio(c1, c2) {
    var l1 = 0.2126 * _lin(c1.r) + 0.7152 * _lin(c1.g) + 0.0722 * _lin(c1.b);
    var l2 = 0.2126 * _lin(c2.r) + 0.7152 * _lin(c2.g) + 0.0722 * _lin(c2.b);
    var hi = Math.max(l1, l2), lo = Math.min(l1, l2);
    return Math.round(((hi + 0.05) / (lo + 0.05)) * 100) / 100;
}

function colorShades(info) {
    if (!info) return [];
    var hsl = rgbToHsl(info.r, info.g, info.b);
    var deltas = [-24, -12, 0, 12, 24];
    var out = [];
    for (var i = 0; i < deltas.length; i++) {
        var l = Math.max(4, Math.min(96, hsl.l + deltas[i]));
        var rgb = hslToRgb(hsl.h, hsl.s, l);
        out.push("#" + toHex2(rgb.r) + toHex2(rgb.g) + toHex2(rgb.b));
    }
    return out;
}

function wcagBadges(info) {
    if (!info) return null;
    var w = _wcagRatio(info, { r: 255, g: 255, b: 255 });
    var b = _wcagRatio(info, { r: 0, g: 0, b: 0 });
    function tag(r) { return r >= 7 ? "AAA" : (r >= 4.5 ? "AA" : (r >= 3 ? "AA+" : "FAIL")); }
    return {
        whiteRatio: w,
        whiteTag: tag(w),
        blackRatio: b,
        blackTag: tag(b),
        bestTag: w >= b ? tag(w) : tag(b)
    };
}

function tokenEstimate(raw) {
    var s = String(raw || "");
    return s.length > 0 ? Math.max(1, Math.ceil(s.length / 4)) : 0;
}

/**
 * Classify a clipboard text payload into a rich display category.
 */
function detectType(raw) {
    var s = String(raw || "").trim();
    if (!s) return "text";
    if (isUrl(s)) return "url";
    if (parseColor(s) !== null) return "color";
    if (decodeJwt(s) !== null) return "jwt";
    if (parseEpoch(s) !== null) return "epoch";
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
    if (kind === "sort_lines") return sortLines(s);
    if (kind === "dedupe_lines") return dedupeLines(s);
    if (kind === "strip_md") return stripMarkdown(s);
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
