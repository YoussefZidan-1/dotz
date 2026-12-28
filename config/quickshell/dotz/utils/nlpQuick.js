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

var CONSTANTS = {
    "speed of light": { v: "299792458 m/s", s: "c — exact speed of light in vacuum" },
    "gravity": { v: "9.80665 m/s²", s: "g — standard Earth gravitational acceleration" },
    "planck": { v: "6.62607015e-34 J·s", s: "h — Planck constant" },
    "avogadro": { v: "6.02214076e23 mol⁻¹", s: "Nₐ — Avogadro constant" },
    "boltzmann": { v: "1.380649e-23 J/K", s: "kB — Boltzmann constant" },
    "golden ratio": { v: "1.6180339887", s: "φ = (1 + √5) / 2" },
    "phi": { v: "1.6180339887", s: "Golden ratio φ = (1 + √5) / 2" },
    "tau": { v: "6.2831853072", s: "τ = 2π" },
    "pi": { v: "3.1415926536", s: "π — circle circumference / diameter" },
    "euler": { v: "2.7182818285", s: "e — Euler's number" }
};

var HTTP_STATUS = {
    200: "OK — Request succeeded",
    201: "Created — Resource created",
    204: "No Content — Success with empty body",
    301: "Moved Permanently — Update URL",
    302: "Found — Temporary redirect",
    304: "Not Modified — Cached copy valid",
    400: "Bad Request — Invalid syntax/params",
    401: "Unauthorized — Authentication required",
    403: "Forbidden — Permission denied",
    404: "Not Found — Resource missing",
    405: "Method Not Allowed — Wrong HTTP verb",
    408: "Request Timeout — Client took too long",
    409: "Conflict — State collision",
    413: "Payload Too Large — Body exceeds limit",
    418: "I'm a teapot — RFC 2324 classic",
    422: "Unprocessable Entity — Validation failed",
    429: "Too Many Requests — Rate limited",
    500: "Internal Server Error — Server crash/bug",
    502: "Bad Gateway — Upstream invalid response",
    503: "Service Unavailable — Overloaded / down",
    504: "Gateway Timeout — Upstream timed out"
};

function _lcm(a, b) {
    a = Math.abs(Math.round(a)); b = Math.abs(Math.round(b));
    return (a === 0 || b === 0) ? 0 : Math.round((a / _gcd(a, b)) * b);
}

function _isPrime(n) {
    n = Math.floor(n);
    if (n < 2) return false;
    if (n < 4) return true;
    if (n % 2 === 0 || n % 3 === 0) return false;
    for (var i = 5; i * i <= n; i += 6) {
        if (n % i === 0 || n % (i + 2) === 0) return false;
    }
    return true;
}

function _primeFactors(n) {
    n = Math.floor(Math.abs(n));
    if (n < 2 || n > 1e12) return null;
    var out = [];
    while (n % 2 === 0) { out.push(2); n = n / 2; }
    for (var d = 3; d * d <= n; d += 2) {
        while (n % d === 0) { out.push(d); n = n / d; }
    }
    if (n > 1) out.push(n);
    return out;
}

function _toRoman(num) {
    num = Math.floor(num);
    if (num < 1 || num > 3999) return null;
    var tbl = [[1000,"M"],[900,"CM"],[500,"D"],[400,"CD"],[100,"C"],[90,"XC"],[50,"L"],[40,"XL"],[10,"X"],[9,"IX"],[5,"V"],[4,"IV"],[1,"I"]];
    var out = "";
    for (var i = 0; i < tbl.length; i++) {
        while (num >= tbl[i][0]) { out += tbl[i][1]; num -= tbl[i][0]; }
    }
    return out;
}

function _fromRoman(str) {
    var s = String(str || "").toUpperCase();
    if (!/^[IVXLCDM]+$/.test(s)) return null;
    var map = { I: 1, V: 5, X: 10, L: 50, C: 100, D: 500, M: 1000 };
    var tot = 0;
    for (var i = 0; i < s.length; i++) {
        var cur = map[s[i]], nxt = map[s[i + 1]] || 0;
        tot += cur < nxt ? -cur : cur;
    }
    return _toRoman(tot) === s ? tot : null;
}

function _chmodToSym(oct) {
    var s = String(oct).padStart ? String(oct).padStart(3, "0") : ("000" + oct).slice(-3);
    if (!/^[0-7]{3}$/.test(s)) return null;
    var out = "";
    for (var i = 0; i < 3; i++) {
        var d = parseInt(s[i], 10);
        out += (d & 4 ? "r" : "-") + (d & 2 ? "w" : "-") + (d & 1 ? "x" : "-");
    }
    return out;
}

function _symToChmod(sym) {
    if (!/^[r\-][w\-][x\-][r\-][w\-][x\-][r\-][w\-][x\-]$/.test(sym)) return null;
    var out = "";
    for (var i = 0; i < 9; i += 3) {
        var d = (sym[i] === "r" ? 4 : 0) + (sym[i + 1] === "w" ? 2 : 0) + (sym[i + 2] === "x" ? 1 : 0);
        out += String(d);
    }
    return out;
}

function _parseNumList(raw) {
    var parts = String(raw || "").split(/[\s,;]+/).filter(function(x) { return x.length > 0; });
    if (parts.length === 0) return null;
    var nums = [];
    for (var i = 0; i < parts.length; i++) {
        var v = parseFloat(parts[i]);
        if (!isFinite(v)) return null;
        nums.push(v);
    }
    return nums;
}

function _fmtMoney(n) {
    if (!isFinite(n)) return "—";
    return (Math.round(n * 100) / 100).toFixed(2).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
}

/**
 * Evaluate natural-language Spotlight query.
 * Returns { kind, value, title, sub, copyText, action?, args? } or null.
 */
function evalNlp(raw, nowArg) {
    var s = String(raw || "").trim();
    // Strip natural question prefixes ("what is ...", "how much is ...", "calculate ...")
    s = s.replace(/^(?:what(?:'s|\s+is)|how\s+(?:much|many)(?:\s+is)?|calc(?:ulate)?|compute|tell\s+me)\s+/i, "").replace(/\?+\s*$/, "").trim();
    if (!s || s.length > 120) return null;
    var sl = s.toLowerCase();
    var now = nowArg instanceof Date ? nowArg : new Date();
    var m;

    // 0. Scientific & math constants
    if (CONSTANTS[sl]) {
        var c = CONSTANTS[sl];
        return { kind: "calc", value: c.v, title: c.v, sub: c.s + " · Enter copies", copyText: c.v };
    }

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

    // 2. Word math: half/double/triple/quarter/square/cube/factorial
    if ((m = sl.match(/^(half|quarter|third|double|twice|triple|square|cube|factorial)\s+(?:of\s+)?(-?\d+(?:\.\d+)?)$/))) {
        var op = m[1], x = parseFloat(m[2]), wv = 0, wsub = "";
        if (op === "half") { wv = x / 2; wsub = x + " ÷ 2"; }
        else if (op === "quarter") { wv = x / 4; wsub = x + " ÷ 4"; }
        else if (op === "third") { wv = x / 3; wsub = x + " ÷ 3"; }
        else if (op === "double" || op === "twice") { wv = x * 2; wsub = x + " × 2"; }
        else if (op === "triple") { wv = x * 3; wsub = x + " × 3"; }
        else if (op === "square") { wv = x * x; wsub = x + "²"; }
        else if (op === "cube") { wv = x * x * x; wsub = x + "³"; }
        else if (op === "factorial") {
            if (x < 0 || x > 170 || Math.floor(x) !== x) return null;
            wv = 1; for (var fk = 2; fk <= x; fk++) wv *= fk;
            wsub = x + "!";
        }
        return { kind: "calc", value: _fmtNum(wv), title: _fmtNum(wv), sub: wsub + " · Enter copies", copyText: _fmtNum(wv) };
    }

    // 3. Stats: average / sum / median / min / max / stddev
    if ((m = sl.match(/^(avg|average|mean|sum|total|median|min|max|stddev|std)\s+(?:of\s+)?(.+)$/))) {
        var sOp = m[1], nums = _parseNumList(m[2]);
        if (nums && nums.length >= 2) {
            var sum = 0, mn = nums[0], mx = nums[0];
            for (var si = 0; si < nums.length; si++) {
                sum += nums[si];
                if (nums[si] < mn) mn = nums[si];
                if (nums[si] > mx) mx = nums[si];
            }
            var mean = sum / nums.length;
            var sv = 0, sLbl = "";
            if (sOp === "sum" || sOp === "total") { sv = sum; sLbl = "Sum of " + nums.length + " values"; }
            else if (sOp === "min") { sv = mn; sLbl = "Minimum of " + nums.length + " values"; }
            else if (sOp === "max") { sv = mx; sLbl = "Maximum of " + nums.length + " values"; }
            else if (sOp === "median") {
                var sorted = nums.slice().sort(function(a, b) { return a - b; });
                var mid = Math.floor(sorted.length / 2);
                sv = sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
                sLbl = "Median of " + nums.length + " values";
            } else if (sOp === "stddev" || sOp === "std") {
                var sq = 0;
                for (var vi = 0; vi < nums.length; vi++) sq += Math.pow(nums[vi] - mean, 2);
                sv = Math.sqrt(sq / nums.length);
                sLbl = "Std dev (σ) · mean=" + _fmtNum(mean);
            } else {
                sv = mean;
                sLbl = "Mean of " + nums.length + " · sum=" + _fmtNum(sum) + " · range=" + _fmtNum(mx - mn);
            }
            return { kind: "calc", value: _fmtNum(sv), title: _fmtNum(sv), sub: sLbl, copyText: _fmtNum(sv) };
        }
    }

    // 4. Number theory: prime check, prime factors, GCD, LCM
    if ((m = sl.match(/^is\s+(\d+)\s+prime$/))) {
        var pn = parseInt(m[1], 10);
        if (pn > 1e12) return null;
        var pr = _isPrime(pn);
        var pf = pr ? [] : (_primeFactors(pn) || []);
        return { kind: "calc", value: pr ? "YES" : "NO", title: pn + (pr ? " IS PRIME" : " is composite"), sub: pr ? "Only divisible by 1 and itself" : ("Factors: " + pf.join(" × ")), copyText: pr ? "prime" : pf.join(" * ") };
    }
    if ((m = sl.match(/^(?:prime\s+)?factors?\s+(?:of\s+)?(\d+)$/))) {
        var fn = parseInt(m[1], 10);
        var fList = _primeFactors(fn);
        if (fList && fList.length > 0) {
            var ft = fList.join(" × ");
            return { kind: "calc", value: ft, title: ft, sub: "Prime factorization of " + fn, copyText: fList.join(" * ") };
        }
    }
    if ((m = sl.match(/^(gcd|lcm)\s+(\d+)[\s,]+(\d+)$/))) {
        var gOp = m[1], ga = parseInt(m[2], 10), gb = parseInt(m[3], 10);
        var gv = gOp === "gcd" ? _gcd(ga, gb) : _lcm(ga, gb);
        return { kind: "calc", value: String(gv), title: String(gv), sub: gOp.toUpperCase() + "(" + ga + ", " + gb + ")", copyText: String(gv) };
    }

    // 5. Percentage off / tax / tip / split / margin / % change
    if ((m = sl.match(/^(?:discount\s+)?(\d+(?:\.\d+)?)\s*%\s*off\s+(\d+(?:\.\d+)?)$/))) {
        var pct = parseFloat(m[1]), base = parseFloat(m[2]);
        var saved = base * (pct / 100), res = base - saved;
        return { kind: "calc", value: _fmtNum(res), title: _fmtNum(res), sub: pct + "% off " + base + " (saves " + _fmtNum(saved) + ")", copyText: _fmtNum(res) };
    }
    if ((m = sl.match(/^(?:tax|vat)\s+(\d+(?:\.\d+)?)\s*%\s*(?:on|of)\s+(\d+(?:\.\d+)?)$/))) {
        var txPct = parseFloat(m[1]), txBase = parseFloat(m[2]);
        var txAmt = txBase * (txPct / 100), txTot = txBase + txAmt;
        return { kind: "calc", value: _fmtNum(txTot), title: _fmtNum(txTot), sub: txPct + "% tax = " + _fmtNum(txAmt) + " on " + txBase, copyText: _fmtNum(txTot) };
    }
    if ((m = sl.match(/^(\d+(?:\.\d+)?)\s*%\s*tip\s+on\s+(\d+(?:\.\d+)?)(?:\s+split\s+(\d+))?$/))) {
        var tPct = parseFloat(m[1]), bill = parseFloat(m[2]), tsp = m[3] ? parseInt(m[3], 10) : 1;
        var tip = bill * (tPct / 100), tot = bill + tip;
        var per = tsp > 1 ? tot / tsp : tot;
        return { kind: "calc", value: _fmtNum(per), title: _fmtNum(per) + (tsp > 1 ? " each" : ""), sub: "Total " + _fmtNum(tot) + " · tip " + _fmtNum(tip) + (tsp > 1 ? (" · " + tsp + " ways") : ""), copyText: _fmtNum(per) };
    }
    if ((m = sl.match(/^(?:percent|pct|%)\s+(?:change|from)\s+(-?\d+(?:\.\d+)?)\s+to\s+(-?\d+(?:\.\d+)?)$/))) {
        var p1 = parseFloat(m[1]), p2 = parseFloat(m[2]);
        if (p1 === 0) return null;
        var pch = ((p2 - p1) / Math.abs(p1)) * 100;
        var sign = pch >= 0 ? "+" : "";
        return { kind: "calc", value: sign + _fmtNum(pch) + "%", title: sign + _fmtNum(pch) + "%", sub: p1 + " → " + p2 + " (Δ " + _fmtNum(p2 - p1) + ")", copyText: sign + _fmtNum(pch) + "%" };
    }
    if ((m = sl.match(/^margin\s+(\d+(?:\.\d+)?)\s+(\d+(?:\.\d+)?)$/))) {
        var cost = parseFloat(m[1]), sell = parseFloat(m[2]);
        if (cost <= 0 || sell <= 0) return null;
        var profit = sell - cost;
        var marg = (profit / sell) * 100;
        var mark = (profit / cost) * 100;
        return { kind: "calc", value: _fmtNum(marg) + "%", title: _fmtNum(marg) + "% margin", sub: "Profit " + _fmtNum(profit) + " · markup " + _fmtNum(mark) + "%", copyText: _fmtNum(marg) + "%" };
    }
    if ((m = sl.match(/^split\s+(\d+(?:\.\d+)?)\s+by\s+(\d+(?:\.\d+)?)$/))) {
        var amt = parseFloat(m[1]), ways = parseFloat(m[2]);
        if (ways === 0) return null;
        var each = amt / ways;
        return { kind: "calc", value: _fmtNum(each), title: _fmtNum(each) + " each", sub: amt + " split " + ways + " ways", copyText: _fmtNum(each) };
    }

    // 6. Finance: loan / mortgage / compound interest / salary
    if ((m = sl.match(/^(?:loan|mortgage)\s+(\d+(?:\.\d+)?)\s+(?:at\s+)?(\d+(?:\.\d+)?)\s*%\s+(?:for\s+)?(\d+(?:\.\d+)?)\s*(y|yr|yrs|year|years|m|mo|mos|months?)?$/))) {
        var P = parseFloat(m[1]), apr = parseFloat(m[2]), term = parseFloat(m[3]), tU = (m[4] || "y").toLowerCase();
        var nPay = tU[0] === "m" ? Math.round(term) : Math.round(term * 12);
        if (P <= 0 || nPay <= 0) return null;
        var rM = apr / 100 / 12;
        var pmt = rM === 0 ? (P / nPay) : (P * rM * Math.pow(1 + rM, nPay)) / (Math.pow(1 + rM, nPay) - 1);
        var totPaid = pmt * nPay, totInt = totPaid - P;
        return { kind: "calc", value: _fmtMoney(pmt), title: _fmtMoney(pmt) + "/mo", sub: "Total interest " + _fmtMoney(totInt) + " · total " + _fmtMoney(totPaid) + " (" + nPay + " mo)", copyText: _fmtMoney(pmt) };
    }
    if ((m = sl.match(/^compound\s+(\d+(?:\.\d+)?)\s+(?:at\s+)?(\d+(?:\.\d+)?)\s*%\s+(?:for\s+)?(\d+(?:\.\d+)?)\s*(y|yr|yrs|year|years)?$/))) {
        var cp = parseFloat(m[1]), cr = parseFloat(m[2]) / 100, cy = parseFloat(m[3]);
        var finalV = cp * Math.pow(1 + cr, cy);
        return { kind: "calc", value: _fmtMoney(finalV), title: _fmtMoney(finalV), sub: "Gain +" + _fmtMoney(finalV - cp) + " (" + (cr * 100) + "%/yr × " + cy + "y)", copyText: _fmtMoney(finalV) };
    }
    if ((m = sl.match(/^(?:\$|usd\s*)?(\d+(?:\.\d+)?)\s*\/\s*(?:h|hr|hour)\s*(?:to\s+yearly|yearly)?$/))) {
        var hr = parseFloat(m[1]), yr = hr * 2080, mo = yr / 12, wk2 = hr * 40;
        return { kind: "calc", value: _fmtMoney(yr), title: _fmtMoney(yr) + "/yr", sub: _fmtMoney(mo) + "/mo · " + _fmtMoney(wk2) + "/wk (40h/wk)", copyText: _fmtMoney(yr) };
    }
    if ((m = sl.match(/^salary\s+(\d+(?:\.\d+)?)$/))) {
        var sal = parseFloat(m[1]);
        return { kind: "calc", value: _fmtMoney(sal / 2080), title: _fmtMoney(sal / 12) + "/mo", sub: _fmtMoney(sal / 2080) + "/hr · " + _fmtMoney(sal / 52) + "/wk", copyText: _fmtMoney(sal / 12) };
    }

    // 7. Health: BMI ("bmi 75 kg 1.80 m" or "bmi 75 180")
    if ((m = sl.match(/^bmi\s+(\d+(?:\.\d+)?)\s*(?:kg)?\s+(\d+(?:\.\d+)?)\s*(cm|m)?$/))) {
        var kg = parseFloat(m[1]), ht = parseFloat(m[2]), hu = m[3] || (ht > 3 ? "cm" : "m");
        var hm = hu === "cm" ? ht / 100 : ht;
        if (kg <= 0 || hm <= 0.5 || hm > 2.6) return null;
        var bmi = kg / (hm * hm);
        var cat = bmi < 18.5 ? "Underweight" : (bmi < 25 ? "Healthy" : (bmi < 30 ? "Overweight" : "Obese"));
        var lo = Math.round(18.5 * hm * hm), hi = Math.round(24.9 * hm * hm);
        return { kind: "calc", value: _fmtNum(bmi), title: "BMI " + (Math.round(bmi * 10) / 10) + " · " + cat, sub: "Healthy range for " + Math.round(hm * 100) + "cm: " + lo + "–" + hi + " kg", copyText: String(Math.round(bmi * 10) / 10) };
    }

    // 8. Geometry & Quadratic solver
    if ((m = sl.match(/^(?:circle(?:\s+area)?\s+(?:r\s*=\s*)?)(\d+(?:\.\d+)?)$/))) {
        var r = parseFloat(m[1]);
        var area = Math.PI * r * r, circ = 2 * Math.PI * r;
        return { kind: "calc", value: _fmtNum(area), title: "Area " + _fmtNum(area), sub: "Circumference " + _fmtNum(circ) + " · d=" + _fmtNum(2 * r), copyText: _fmtNum(area) };
    }
    if ((m = sl.match(/^sphere(?:\s+volume)?\s+(?:r\s*=\s*)?(\d+(?:\.\d+)?)$/))) {
        var sr = parseFloat(m[1]);
        var vol = (4 / 3) * Math.PI * sr * sr * sr, sa = 4 * Math.PI * sr * sr;
        return { kind: "calc", value: _fmtNum(vol), title: "Vol " + _fmtNum(vol), sub: "Surface area " + _fmtNum(sa), copyText: _fmtNum(vol) };
    }
    if ((m = sl.match(/^(?:hypotenuse|pythagorean)\s+(\d+(?:\.\d+)?)\s+(\d+(?:\.\d+)?)$/))) {
        var pa = parseFloat(m[1]), pb = parseFloat(m[2]), pc = Math.sqrt(pa * pa + pb * pb);
        return { kind: "calc", value: _fmtNum(pc), title: "c = " + _fmtNum(pc), sub: "√(" + pa + "² + " + pb + "²)", copyText: _fmtNum(pc) };
    }
    if ((m = sl.match(/^quad\s+(-?\d+(?:\.\d+)?)\s+(-?\d+(?:\.\d+)?)\s+(-?\d+(?:\.\d+)?)$/))) {
        var qa = parseFloat(m[1]), qb = parseFloat(m[2]), qc = parseFloat(m[3]);
        if (qa === 0) return null;
        var disc = qb * qb - 4 * qa * qc;
        if (disc < 0) return { kind: "calc", value: "No real roots", title: "Complex roots (Δ=" + _fmtNum(disc) + ")", sub: (-qb / (2 * qa)) + " ± " + _fmtNum(Math.sqrt(-disc) / (2 * qa)) + "i", copyText: "Δ=" + _fmtNum(disc) };
        var r1 = (-qb + Math.sqrt(disc)) / (2 * qa), r2 = (-qb - Math.sqrt(disc)) / (2 * qa);
        var vx = -qb / (2 * qa), vy = qa * vx * vx + qb * vx + qc;
        return { kind: "calc", value: _fmtNum(r1) + ", " + _fmtNum(r2), title: "x = " + _fmtNum(r1) + ", " + _fmtNum(r2), sub: "Δ=" + _fmtNum(disc) + " · vertex (" + _fmtNum(vx) + ", " + _fmtNum(vy) + ")", copyText: _fmtNum(r1) + ", " + _fmtNum(r2) };
    }

    // 9. Network download ETA: "download 50gb at 100mbps" / "transfer 10gb at 500mb/s"
    if ((m = sl.match(/^(?:download|transfer|dl)\s+(\d+(?:\.\d+)?)\s*(kb|mb|gb|tb)\s+(?:at|@)\s+(\d+(?:\.\d+)?)\s*(kbps|mbps|gbps|kb\/s|mb\/s|gb\/s)$/))) {
        var sz = parseFloat(m[1]), szU = m[2], spd = parseFloat(m[3]), spdU = m[4];
        var bits = sz * (szU === "kb" ? 8e3 : (szU === "mb" ? 8e6 : (szU === "gb" ? 8e9 : 8e12)));
        var bps = spd * (spdU === "kbps" ? 1e3 : (spdU === "mbps" ? 1e6 : (spdU === "gbps" ? 1e9 : (spdU === "kb/s" ? 8e3 : (spdU === "mb/s" ? 8e6 : 8e9)))));
        if (bps <= 0) return null;
        var secs = bits / bps;
        var eta = secs < 60 ? (_fmtNum(secs) + "s") : (secs < 3600 ? (Math.floor(secs / 60) + "m " + Math.round(secs % 60) + "s") : (Math.floor(secs / 3600) + "h " + Math.floor((secs % 3600) / 60) + "m"));
        return { kind: "calc", value: eta, title: eta, sub: sz + szU.toUpperCase() + " @ " + spd + spdU + " · Enter copies", copyText: eta };
    }

    // 10. Developer Brain: chmod, CIDR, HTTP status, ASCII, Roman numerals, aspect
    if ((m = sl.match(/^chmod\s+([0-7]{3})$/))) {
        var sym = _chmodToSym(m[1]);
        if (sym) return { kind: "calc", value: sym, title: sym, sub: "chmod " + m[1] + " (owner/group/other)", copyText: sym };
    }
    if ((m = sl.match(/^chmod\s+([rwx\-]{9})$/))) {
        var oct = _symToChmod(m[1]);
        if (oct) return { kind: "calc", value: oct, title: "chmod " + oct, sub: m[1] + " → octal", copyText: oct };
    }
    if ((m = sl.match(/^cidr\s+\/?(\d{1,2})$/))) {
        var pfx = parseInt(m[1], 10);
        if (pfx >= 0 && pfx <= 32) {
            var maskInt = pfx === 0 ? 0 : ((0xFFFFFFFF << (32 - pfx)) >>> 0);
            var maskStr = ((maskInt >>> 24) & 255) + "." + ((maskInt >>> 16) & 255) + "." + ((maskInt >>> 8) & 255) + "." + (maskInt & 255);
            var totalH = Math.pow(2, 32 - pfx);
            var usable = pfx >= 31 ? totalH : Math.max(0, totalH - 2);
            return { kind: "calc", value: maskStr, title: maskStr, sub: "/" + pfx + " · " + usable.toLocaleString("en-US") + " usable hosts", copyText: maskStr };
        }
    }
    if ((m = sl.match(/^(?:http|status)\s+(\d{3})$/))) {
        var code = parseInt(m[1], 10);
        if (HTTP_STATUS[code]) return { kind: "calc", value: String(code) + " " + HTTP_STATUS[code].split(" — ")[0], title: code + " " + HTTP_STATUS[code].split(" — ")[0], sub: HTTP_STATUS[code].split(" — ")[1] || "HTTP Status", copyText: String(code) };
    }
    if ((m = s.match(/^ascii\s+(.)$/i))) {
        var cc = m[1].charCodeAt(0);
        return { kind: "calc", value: String(cc), title: String(cc) + "  (0x" + cc.toString(16).toUpperCase() + ")", sub: "Char '" + m[1] + "' · binary 0b" + cc.toString(2), copyText: String(cc) };
    }
    if ((m = sl.match(/^char\s+(\d{1,3})$/))) {
        var cv = parseInt(m[1], 10);
        if (cv >= 32 && cv <= 126) return { kind: "calc", value: String.fromCharCode(cv), title: "'" + String.fromCharCode(cv) + "'", sub: "ASCII " + cv + " (0x" + cv.toString(16).toUpperCase() + ")", copyText: String.fromCharCode(cv) };
    }
    if ((m = sl.match(/^roman\s+(\d{1,4})$/))) {
        var rom = _toRoman(parseInt(m[1], 10));
        if (rom) return { kind: "calc", value: rom, title: rom, sub: m[1] + " in Roman numerals", copyText: rom };
    }
    if ((m = s.match(/^([IVXLCDM]{2,})\s+(?:in|to)\s+dec$/i))) {
        var rv = _fromRoman(m[1]);
        if (rv !== null) return { kind: "calc", value: String(rv), title: String(rv), sub: m[1].toUpperCase() + " → decimal", copyText: String(rv) };
    }
    if ((m = sl.match(/^(\d+)\s*[x×]\s*(\d+)\s+(?:aspect|ratio|rgba|mem)$/))) {
        var w = parseInt(m[1], 10), h = parseInt(m[2], 10);
        if (w <= 0 || h <= 0) return null;
        if (sl.indexOf("aspect") >= 0 || sl.indexOf("ratio") >= 0) {
            var g = _gcd(w, h);
            var ratio = (w / g) + ":" + (h / g);
            return { kind: "calc", value: ratio, title: ratio, sub: "Aspect ratio of " + w + "×" + h + " (" + (w * h).toLocaleString("en-US") + " px)", copyText: ratio };
        }
        var mb = (w * h * 4) / (1024 * 1024);
        return { kind: "calc", value: _fmtNum(mb) + " MB", title: _fmtNum(mb) + " MB / frame", sub: w + "×" + h + " RGBA8 · " + _fmtNum(mb * 60) + " MB/s @ 60fps", copyText: _fmtNum(mb) + " MB" };
    }

    // 11. Durations: "2h 35m in minutes", "5000 s to hm"
    if ((m = sl.match(/^(.+?)\s+(?:in|to)\s+(min|mins|minutes|h|hr|hrs|hours|s|sec|secs|seconds|hm)$/))) {
        var mins = _parseDurationMinutes(m[1]);
        if (mins !== null) {
            var u = m[2];
            var out = "";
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

    // 12. Radix conversions: "0b101101 in hex", "255 in bin", "0xff in dec"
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

    // 13. Days until / since YYYY-MM-DD
    if ((m = sl.match(/^days\s+(until|since)\s+(\d{4}-\d{2}-\d{2})$/))) {
        var dir = m[1], dt = new Date(m[2] + "T00:00:00");
        if (isNaN(dt.getTime())) return null;
        var startDay = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        var diffD = Math.round((dir === "until" ? (dt - startDay) : (startDay - dt)) / 86400000);
        var label = diffD + " day" + (Math.abs(diffD) === 1 ? "" : "s");
        return { kind: "calc", value: String(diffD), title: label, sub: dir + " " + m[2], copyText: String(diffD) };
    }

    // 14. Date in N days
    if ((m = sl.match(/^date\s+in\s+(-?\d+)\s+days?$/))) {
        var add = parseInt(m[1], 10);
        var fut = new Date(now.getFullYear(), now.getMonth(), now.getDate() + add);
        var fs = fut.getFullYear() + "-" + _pad2(fut.getMonth() + 1) + "-" + _pad2(fut.getDate());
        return { kind: "calc", value: fs, title: fs, sub: add + " days from today", copyText: fs };
    }

    // 15. World clocks: "time in tokyo"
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

    // 16. Natural-language reminders & timers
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

    // 17. Natural-language alarms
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
