.pragma library

// Pure JS snippet template variable expander.
// Supports: {{date}}, {{time}}, {{datetime}}, {{year}}, {{clipboard}}, {{uuid}}

function _pad2(n) {
    return n < 10 ? ("0" + n) : String(n);
}

function makeUuid(entropyHex) {
    var src = String(entropyHex || "").replace(/[^0-9a-f]/gi, "").toLowerCase();
    var hex = "";
    for (var i = 0; i < 32; i++) {
        if (i < src.length) {
            hex += src[i];
        } else {
            hex += Math.floor(Math.random() * 16).toString(16);
        }
    }
    var b = hex.split("");
    b[12] = "4";
    var v = parseInt(b[16], 16);
    b[16] = ((v & 0x3) | 0x8).toString(16);
    var s = b.join("");
    return s.slice(0, 8) + "-" + s.slice(8, 12) + "-" + s.slice(12, 16) + "-" + s.slice(16, 20) + "-" + s.slice(20, 32);
}

function expand(template, ctx) {
    var s = String(template || "");
    var c = ctx || {};
    var now = c.now instanceof Date ? c.now : new Date();
    var clip = String(c.clipboard || "");
    var yyyy = String(now.getFullYear());
    var dateStr = yyyy + "-" + _pad2(now.getMonth() + 1) + "-" + _pad2(now.getDate());
    var timeStr = _pad2(now.getHours()) + ":" + _pad2(now.getMinutes());
    var dtStr = dateStr + " " + timeStr;
    return s.replace(/\{\{\s*(date|time|datetime|year|clipboard|uuid)\s*\}\}/gi, function(_, key) {
        var k = key.toLowerCase();
        if (k === "date") return dateStr;
        if (k === "time") return timeStr;
        if (k === "datetime") return dtStr;
        if (k === "year") return yyyy;
        if (k === "clipboard") return clip;
        if (k === "uuid") return makeUuid(c.entropyHex || "");
        return "";
    });
}
