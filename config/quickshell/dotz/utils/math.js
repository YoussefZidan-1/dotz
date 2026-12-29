.pragma library

// Safe recursive-descent math evaluator for the Smart Spotlight calculator.
// Never uses eval() or Function(); supports +, -, *, /, %, ^, parentheses,
// "X% of Y", constants (pi, e), and sqrt/abs/sin/cos/tan/log/ln/round/floor/ceil.

/**
 * Format a numeric result without IEEE-754 trailing dust (e.g. 0.30000000004).
 */
function formatNum(v) {
    return String(Math.round(v * 1e10) / 1e10)
}

function evalUnitConvert(raw) {
    const s = String(raw || "").trim()
    const m = s.match(/^([+\-]?(?:\d+\.?\d*|\.\d+))\s*([a-zA-Z°]+)\s+(?:to|in|as|->)\s+([a-zA-Z°]+)$/i)
    if (!m) return null
    const val = parseFloat(m[1])
    if (!isFinite(val)) return null
    const from = m[2].toLowerCase().replace(/^°/, "")
    const to = m[3].toLowerCase().replace(/^°/, "")

    // Temperature (affine)
    const isC = u => u === "c" || u === "celsius"
    const isF = u => u === "f" || u === "fahrenheit"
    const isK = u => u === "k" || u === "kelvin"
    if ((isC(from) || isF(from) || isK(from)) && (isC(to) || isF(to) || isK(to))) {
        const c = isC(from) ? val : (isF(from) ? (val - 32) * 5 / 9 : val - 273.15)
        const out = isC(to) ? c : (isF(to) ? c * 9 / 5 + 32 : c + 273.15)
        return formatNum(out) + (isK(to) ? " K" : (" °" + (isC(to) ? "C" : "F")))
    }

    // Multiplicative unit tables (value in base unit)
    const tables = [
        // Length
        { mm: 0.001, cm: 0.01, m: 1, km: 1000, in: 0.0254, ft: 0.3048, yd: 0.9144, mi: 1609.344, nmi: 1852 },
        // Mass
        { mg: 0.001, g: 1, kg: 1000, t: 1000000, oz: 28.349523125, lb: 453.59237, lbs: 453.59237, st: 6350.29318 },
        // Data
        { b: 1, kb: 1024, mb: 1048576, gb: 1073741824, tb: 1099511627776, pb: 1125899906842624, kib: 1024, mib: 1048576, gib: 1073741824, tib: 1099511627776 },
        // Time
        { ms: 0.001, s: 1, sec: 1, min: 60, h: 3600, hr: 3600, d: 86400, day: 86400, wk: 604800, week: 604800, yr: 31557600, year: 31557600 },
        // Speed
        { mps: 1, kmh: 0.2777777778, kph: 0.2777777778, mph: 0.44704, kt: 0.5144444444, knot: 0.5144444444, knots: 0.5144444444 },
        // Volume
        { ml: 0.001, l: 1, gal: 3.785411784, qt: 0.946352946, pt: 0.473176473, cup: 0.2365882365, tbsp: 0.0147867648, tsp: 0.0049289216, floz: 0.0295735296 },
        // Area
        { mm2: 0.000001, cm2: 0.0001, m2: 1, ha: 10000, km2: 1000000, ft2: 0.09290304, yd2: 0.83612736, acre: 4046.8564224, acres: 4046.8564224, mi2: 2589988.110336 },
        // Energy
        { j: 1, kj: 1000, cal: 4.184, kcal: 4184, wh: 3600, kwh: 3600000, btu: 1055.05585 },
        // Pressure
        { pa: 1, kpa: 1000, hpa: 100, bar: 100000, mbar: 100, psi: 6894.757293, atm: 101325 },
        // Angle
        { deg: 1, rad: 57.2957795131, grad: 0.9, turn: 360 },
        // Frequency
        { hz: 1, khz: 1000, mhz: 1000000, ghz: 1000000000 }
    ]
    for (let i = 0; i < tables.length; i++) {
        const t = tables[i]
        if (t[from] && t[to]) {
            return formatNum(val * t[from] / t[to]) + " " + m[3]
        }
    }
    return null
}

/**
 * Return true when a Spotlight query looks like a mathematical expression or unit conversion.
 */
function looksLikeMath(s) {
    const t = String(s || "").trim()
    if (t.length < 2) return false
    if (evalUnitConvert(t) !== null) return true
    if (/^=\s*\S/.test(t)) return true
    if (/^0[xXbB][0-9a-fA-F]+$/.test(t)) return true
    if (/^\d+(?:\.\d+)?\s*%\s*(?:of|\*)\s*\d+/i.test(t)) return true
    if (/^(sqrt|cbrt|abs|sin|cos|tan|asin|acos|atan|log|log2|ln|exp|round|floor|ceil)\s*\(/i.test(t)) return true
    if (/^\d{1,3}\s*!$/.test(t)) return true
    if (/^(?:pi|tau|phi|e)\b/i.test(t) && /[+\-*/%^×÷−]/.test(t)) return true
    return /^[0-9a-fA-FxXbB.\s()+\-*/%^×÷−eE]+$/.test(t)
        && (/[+\-*/%^×÷−]/.test(t) || /0[xXbB][0-9a-fA-F]+/.test(t))
        && /\d/.test(t)
}

/**
 * Safely evaluate a math expression string. Returns null on invalid input.
 */
function evalMath(raw) {
    let expr = String(raw || "").trim()
    if (expr.length === 0) return null

    const unitRes = evalUnitConvert(expr)
    if (unitRes !== null) return unitRes

    // Natural speed aliases like "100 km/h to mph"
    const spdNorm = expr.replace(/km\/h/gi, "kmh").replace(/m\/s/gi, "mps")
    if (spdNorm !== expr) {
        const spRes = evalUnitConvert(spdNorm)
        if (spRes !== null) return spRes
    }

    const pctOf = expr.match(/^([0-9.]+)\s*%\s*(?:of|\*)\s*([0-9.]+)$/i)
    if (pctOf) {
        const v = (parseFloat(pctOf[1]) / 100) * parseFloat(pctOf[2])
        if (isFinite(v)) return formatNum(v)
    }

    expr = expr.replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-")
    // Convert hex / binary literals before constant/implicit-multiplication passes.
    expr = expr.replace(/\b0x([0-9a-f]+)\b/gi, (_, h) => String(parseInt(h, 16)))
    expr = expr.replace(/\b0b([01]+)\b/gi, (_, b) => String(parseInt(b, 2)))
    // Support trailing percentage adjustments like "100 - 15%" or "200 + 10%" (without breaking modulo "50% 7").
    expr = expr.replace(/(\d+(?:\.\d+)?)\s*([+\-])\s*(\d+(?:\.\d+)?)\s*%(?!\s*[\d.(])/g, "($1 $2 ($1 * $3 / 100))")
    // Insert implicit multiplication: 2pi, 2e (NOT 1e5 / 2.5e-3), 2(3+4), (2)(3), 3sqrt(4), (2)3.
    expr = expr.replace(/(\d)\s*(pi)(?!\w)/gi, "$1*$2")
    expr = expr.replace(/(\d)\s*(e)(?![0-9+\-]|\w)/gi, "$1*$2")
    // Don't break log2(x) into log2*(x)!
    expr = expr.replace(/(\d)\s*\(/g, (m, d, off) => (d === "2" && expr.slice(Math.max(0, off - 3), off).toLowerCase() === "log") ? m : (d + "*("))
    expr = expr.replace(/\)\s*(\d)/g, ")*$1")
    expr = expr.replace(/\)\s*\(/g, ")*(")
    expr = expr.replace(/(\d)\s*(sqrt|cbrt|abs|sin|cos|tan|asin|acos|atan|log2|log|ln|exp|round|floor|ceil)\s*\(/gi, "$1*$2(")
    // Replace constants `pi`, `tau`, `phi`, and Euler's `e` (excluding scientific notation like 1e5 / 2.5e-3).
    expr = expr.replace(/\btau\b/gi, "(" + String(Math.PI * 2) + ")")
    expr = expr.replace(/\bphi\b/gi, "(" + String((1 + Math.sqrt(5)) / 2) + ")")
    expr = expr.replace(/\bpi\b/gi, "(" + String(Math.PI) + ")")
    expr = expr.replace(/(^|[^0-9.])e(?![0-9+\-]|(?:\w))/gi, "$1(" + String(Math.E) + ")")

    let pos = 0
    function skip() { while (pos < expr.length && expr[pos] === " ") pos++ }
    function parseExpr() {
        let v = parseTerm(); if (v === null) return null
        while (true) {
            skip(); const ch = expr[pos]
            if (ch === "+" || ch === "-") { pos++; const r = parseTerm(); if (r === null) return null; v = ch === "+" ? v + r : v - r }
            else break
        }
        return v
    }
    function parseTerm() {
        let v = parsePow(); if (v === null) return null
        while (true) {
            skip(); const ch = expr[pos]
            if (ch === "*" || ch === "/" || ch === "%") {
                pos++; const r = parsePow(); if (r === null) return null
                if (ch === "*") v = v * r
                else if (ch === "/") v = r === 0 ? NaN : v / r
                else v = r === 0 ? NaN : v % r
            } else break
        }
        return v
    }
    function parsePow() {
        let v = parseUnary(); if (v === null) return null
        skip()
        if (expr[pos] === "^") { pos++; const r = parsePow(); if (r === null) return null; v = Math.pow(v, r) }
        return v
    }
    function parseUnary() {
        skip()
        if (expr[pos] === "+") { pos++; return parseUnary() }
        if (expr[pos] === "-") { pos++; const v = parseUnary(); return v === null ? null : -v }
        return parsePrimary()
    }
    function parsePrimary() {
        skip()
        if (expr[pos] === "(") {
            pos++; const v = parseExpr(); skip()
            if (expr[pos] !== ")") return null
            pos++; return v
        }
        const fnMatch = expr.slice(pos).match(/^(sqrt|cbrt|abs|sin|cos|tan|asin|acos|atan|log2|log|ln|exp|round|floor|ceil)\s*\(/i)
        if (fnMatch) {
            const fn = fnMatch[1].toLowerCase(); pos += fnMatch[0].length
            const arg = parseExpr(); skip()
            if (arg === null || expr[pos] !== ")") return null
            pos++
            if (fn === "sqrt") return Math.sqrt(arg)
            if (fn === "cbrt") return Math.cbrt(arg)
            if (fn === "abs") return Math.abs(arg)
            if (fn === "sin") return Math.sin(arg)
            if (fn === "cos") return Math.cos(arg)
            if (fn === "tan") return Math.tan(arg)
            if (fn === "asin") return Math.asin(arg)
            if (fn === "acos") return Math.acos(arg)
            if (fn === "atan") return Math.atan(arg)
            if (fn === "log") return Math.log10(arg)
            if (fn === "log2") return Math.log2(arg)
            if (fn === "ln") return Math.log(arg)
            if (fn === "exp") return Math.exp(arg)
            if (fn === "round") return Math.round(arg)
            if (fn === "floor") return Math.floor(arg)
            if (fn === "ceil") return Math.ceil(arg)
        }
        const numMatch = expr.slice(pos).match(/^(?:\d+\.?\d*|\.\d+)(?:[eE][+\-]?\d+)?/)
        if (numMatch) {
            pos += numMatch[0].length
            let v = parseFloat(numMatch[0])
            // Factorial postfix (e.g. "7!" -> 5040, capped at 170 to stay finite)
            if (expr[pos] === "!" && v >= 0 && v <= 170 && Math.floor(v) === v) {
                pos += 1
                let f = 1
                for (let k = 2; k <= v; k++) f *= k
                v = f
            }
            // Standalone postfix percent (e.g. "50%" -> 0.5) when not followed by modulo operand.
            const rest = expr.slice(pos)
            if (/^%(?!\s*[\d.(a-zA-Z])/.test(rest)) {
                pos += 1
                v = v / 100
            }
            return v
        }
        return null
    }

    const res = parseExpr(); skip()
    if (res === null || pos !== expr.length || !isFinite(res)) return null
    return formatNum(res)
}
