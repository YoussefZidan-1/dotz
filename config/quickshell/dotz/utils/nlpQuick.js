.pragma library

// Pure JS offline Natural-Language Intelligence for Smart Spotlight (0 ms, 0 cloud!).
// Supports everyday math phrases, aspect ratios, durations, radix conversions,
// world clocks, date deltas, and quick reminder/timer/alarm parsing.

var CITY_TZ = {
    tokyo: "Asia/Tokyo",
    japan: "Asia/Tokyo",
    london: "Europe/London",
    uk: "Europe/London",
    ny: "America/New_York",
    nyc: "America/New_York",
    "new york": "America/New_York",
    la: "America/Los_Angeles",
    sf: "America/Los_Angeles",
    cairo: "Africa/Cairo",
    egypt: "Africa/Cairo",
    paris: "Europe/Paris",
    berlin: "Europe/Berlin",
    dubai: "Asia/Dubai",
    riyadh: "Asia/Riyadh",
    istanbul: "Europe/Istanbul",
    sydney: "Australia/Sydney",
    singapore: "Asia/Singapore",
    seoul: "Asia/Seoul",
    india: "Asia/Kolkata",
    mumbai: "Asia/Kolkata",
    utc: "UTC",
    gmt: "UTC"
};

function _gcd(a, b) {
    a = Math.abs(Math.round(a)); b = Math.abs(Math.round(b));
    while (b !== 0) { var t = b; b = a % b; a = t; }
    return a || 1;
}

function _pad2(n) { return n < 10 ? ("0" + n) : String(n); }

function _fmtNum(n) {
    if (!isFinite(n)) return String(n);
    var r = Math.round(n * 10000) / 10000;
    return String(r);
}

function _parseDurationMinutes(str) {
    var s = String(str || "").trim().toLowerCase();
    var totalMin = 0;
    var matched = false;
    var re = /(\d+(?:\.\d+)?)\s*(d|day|days|h|hr|hrs|hour|hours|m|min|mins|minute|minutes|s|sec|secs|second|seconds)\b/g;
    var m;
    while ((m = re.exec(s)) !== null) {
        matched = true;
        var val = parseFloat(m[1]);
        var u = m[2];
        if (u[0] === "d") totalMin += val * 1440;
        else if (u[0] === "h") totalMin += val * 60;
        else if (u[0] === "m") totalMin += val;
        else if (u[0] === "s") totalMin += val / 60;
    }
    return matched ? totalMin : null;
}

/**
 * Evaluate natural-language Spotlight query.
 * Returns { kind, value, title, sub, copyText, action?, args? } or null.
 */
function evalNlp(raw, nowArg) {
    var s = String(raw || "").trim();
    if (!s || s.length > 96) return null;
    var sl = s.toLowerCase();
    var now = nowArg instanceof Date ? nowArg : new Date();
    var m;

    // 1. Everyday date/time shortcuts
    if (sl === "now" || sl === "iso") {
        var iso = now.toISOString();
        return { kind: "calc", value: iso, title: iso, sub: "ISO-8601 UTC timestamp · Enter copies", copyText: iso };
    }
    if (sl === "today") {
        var td = now.getFullYear() + "-" + _pad2(now.getMonth() + 1) + "-" + _pad2(now.getDate());
        return { kind: "calc", value: td, title: td, sub: "Today's date · Enter copies", copyText: td };
    }
    if (sl === "week number" || sl === "weeknum") {
        var tmp = new Date(Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()));
        var dayNum = tmp.getUTCDay() || 7;
        tmp.setUTCDate(tmp.getUTCDate() + 4 - dayNum);
        var yearStart = new Date(Date.UTC(tmp.getUTCFullYear(), 0, 1));
        var wk = Math.ceil((((tmp - yearStart) / 86400000) + 1) / 7);
        return { kind: "calc", value: "W" + wk, title: "Week " + wk, sub: "ISO-8601 week of " + now.getFullYear(), copyText: String(wk) };
    }

    // 2. Percentage off / tip / split
    if ((m = sl.match(/^(\d+(?:\.\d+)?)\s*%\s*off\s+(\d+(?:\.\d+)?)$/))) {
        var pct = parseFloat(m[1]), base = parseFloat(m[2]);
        var saved = base * (pct / 100), res = base - saved;
        return { kind: "calc", value: _fmtNum(res), title: _fmtNum(res), sub: pct + "% off " + base + " (saves " + _fmtNum(saved) + ")", copyText: _fmtNum(res) };
    }
    if ((m = sl.match(/^(\d+(?:\.\d+)?)\s*%\s*tip\s+on\s+(\d+(?:\.\d+)?)$/))) {
        var tPct = parseFloat(m[1]), bill = parseFloat(m[2]);
        var tip = bill * (tPct / 100), tot = bill + tip;
        return { kind: "calc", value: _fmtNum(tot), title: _fmtNum(tot), sub: "Tip " + _fmtNum(tip) + " (" + tPct + "% on " + bill + ")", copyText: _fmtNum(tot) };
    }
    if ((m = sl.match(/^split\s+(\d+(?:\.\d+)?)\s+by\s+(\d+(?:\.\d+)?)$/))) {
        var amt = parseFloat(m[1]), ways = parseFloat(m[2]);
        if (ways === 0) return null;
        var each = amt / ways;
        return { kind: "calc", value: _fmtNum(each), title: _fmtNum(each) + " each", sub: amt + " split " + ways + " ways", copyText: _fmtNum(each) };
    }

    // 3. Aspect ratio: "1920x1080 aspect"
    if ((m = sl.match(/^(\d+)\s*[x×]\s*(\d+)\s+aspect$/))) {
        var w = parseInt(m[1], 10), h = parseInt(m[2], 10);
        if (w <= 0 || h <= 0) return null;
        var g = _gcd(w, h);
        var ratio = (w / g) + ":" + (h / g);
        return { kind: "calc", value: ratio, title: ratio, sub: "Aspect ratio of " + w + "×" + h, copyText: ratio };
    }

    // 4. Durations: "2h 35m in minutes", "5000 s to hm"
    if ((m = sl.match(/^(.+?)\s+(?:in|to)\s+(min|mins|minutes|h|hr|hrs|hours|s|sec|secs|seconds|hm)$/))) {
        var mins = _parseDurationMinutes(m[1]);
        if (mins !== null) {
            var u = m[2];
            var out = "", unit = "";
            if (u === "hm") {
                var totS = Math.round(mins * 60);
                var hh = Math.floor(totS / 3600);
                var mm = Math.floor((totS % 3600) / 60);
                var ss = totS % 60;
                out = hh + "h " + mm + "m" + (ss > 0 ? (" " + ss + "s") : "");
            } else if (u[0] === "s") {
                out = _fmtNum(mins * 60) + " s";
            } else if (u[0] === "h") {
                out = _fmtNum(mins / 60) + " h";
            } else {
                out = _fmtNum(mins) + " min";
            }
            return { kind: "calc", value: out, title: out, sub: "Duration conversion", copyText: out };
        }
    }

    // 5. Radix conversions: "0b101101 in hex", "255 in bin", "0xff in dec"
    if ((m = sl.match(/^(0b[01]+|0x[0-9a-f]+|0o[0-7]+|\d+)\s+(?:in|to)\s+(hex|bin|oct|dec)$/))) {
        var rawN = m[1], target = m[2];
        var val = rawN.indexOf("0b") === 0 ? parseInt(rawN.slice(2), 2)
            : (rawN.indexOf("0o") === 0 ? parseInt(rawN.slice(2), 8)
            : (rawN.indexOf("0x") === 0 ? parseInt(rawN.slice(2), 16) : parseInt(rawN, 10)));
        if (!isFinite(val)) return null;
        var outR = target === "hex" ? ("0x" + val.toString(16).toUpperCase())
            : (target === "bin" ? ("0b" + val.toString(2))
            : (target === "oct" ? ("0o" + val.toString(8)) : String(val)));
        return { kind: "calc", value: outR, title: outR, sub: rawN + " → " + target.toUpperCase(), copyText: outR };
    }

    // 6. Days until / since YYYY-MM-DD
    if ((m = sl.match(/^days\s+(until|since)\s+(\d{4}-\d{2}-\d{2})$/))) {
        var dir = m[1], dt = new Date(m[2] + "T00:00:00");
        if (isNaN(dt.getTime())) return null;
        var startDay = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        var diffD = Math.round((dir === "until" ? (dt - startDay) : (startDay - dt)) / 86400000);
        var label = diffD + " day" + (Math.abs(diffD) === 1 ? "" : "s");
        return { kind: "calc", value: String(diffD), title: label, sub: dir + " " + m[2], copyText: String(diffD) };
    }

    // 7. Date in N days
    if ((m = sl.match(/^date\s+in\s+(-?\d+)\s+days?$/))) {
        var add = parseInt(m[1], 10);
        var fut = new Date(now.getFullYear(), now.getMonth(), now.getDate() + add);
        var fs = fut.getFullYear() + "-" + _pad2(fut.getMonth() + 1) + "-" + _pad2(fut.getDate());
        return { kind: "calc", value: fs, title: fs, sub: add + " days from today", copyText: fs };
    }

    // 8. World clocks: "time in tokyo"
    if ((m = sl.match(/^time\s+in\s+([a-z ]+)$/))) {
        var city = m[1].trim();
        var tz = CITY_TZ[city];
        if (tz) {
            try {
                var formatted = new Intl.DateTimeFormat("en-US", { timeZone: tz, hour: "2-digit", minute: "2-digit", weekday: "short" }).format(now);
                return { kind: "calc", value: formatted, title: formatted, sub: city.toUpperCase() + " (" + tz + ")", copyText: formatted };
            } catch (e) {}
        }
    }

    // 9. Natural-language reminders & timers: "remind me in 20m to check oven", "timer 15m pasta"
    if ((m = s.match(/^(?:remind(?:\s+me)?(?:\s+in)?\s+)(\d+)\s*(m|min|mins|h|hr|hrs)\s+(?:to\s+)?(.+)$/i))) {
        var rNum = parseInt(m[1], 10);
        var rMins = m[2].toLowerCase()[0] === "h" ? rNum * 60 : rNum;
        var rText = m[3].trim();
        if (rMins > 0 && rText) {
            return {
                kind: "cmd",
                action: "nlp_timer",
                minutes: rMins,
                label: rText,
                title: "Remind in " + rMins + "m: " + rText,
                sub: "Creates a live countdown note timer · Enter",
                copyText: ""
            };
        }
    }
    if ((m = s.match(/^timer\s+(\d+)\s*(m|min|mins|h|hr|hrs)\s*(.*)$/i))) {
        var tmNum = parseInt(m[1], 10);
        var tmMins = m[2].toLowerCase()[0] === "h" ? tmNum * 60 : tmNum;
        var tmText = (m[3] || "Timer").trim();
        if (tmMins > 0) {
            return {
                kind: "cmd",
                action: "nlp_timer",
                minutes: tmMins,
                label: tmText,
                title: "Timer " + tmMins + "m: " + tmText,
                sub: "Creates a live countdown note timer · Enter",
                copyText: ""
            };
        }
    }

    // 10. Natural-language alarms: "alarm at 7:30am wake up", "alarm 07:30 wake"
    if ((m = s.match(/^alarm\s+(?:at\s+)?(\d{1,2}):(\d{2})\s*(am|pm)?\s*(.*)$/i))) {
        var ah = parseInt(m[1], 10), am = parseInt(m[2], 10);
        var ap = (m[3] || "").toLowerCase();
        var albl = (m[4] || "Alarm").trim();
        if (ap === "pm" && ah < 12) ah += 12;
        if (ap === "am" && ah === 12) ah = 0;
        if (ah >= 0 && ah < 24 && am >= 0 && am < 60) {
            return {
                kind: "cmd",
                action: "nlp_alarm",
                hour: ah,
                minute: am,
                label: albl,
                title: "Set Alarm " + _pad2(ah) + ":" + _pad2(am) + " — " + albl,
                sub: "Creates a persistent alarm · Enter",
                copyText: ""
            };
        }
    }

    return null;
}
