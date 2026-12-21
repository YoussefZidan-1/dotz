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

/**
 * Return true when a Spotlight query looks like a mathematical expression.
 */
function looksLikeMath(s) {
    const t = String(s || "").trim()
    if (t.length < 2) return false
    if (/^=\s*\S/.test(t)) return true
    if (/^\d+\s*%\s*of\s*\d+/i.test(t)) return true
    if (/^(sqrt|abs|sin|cos|tan|log|ln|round|floor|ceil)\s*\(/i.test(t)) return true
    return /^[0-9.\s()+\-*/%^×÷−]+$/.test(t) && /[+\-*/%^×÷−]/.test(t) && /\d/.test(t)
}

/**
 * Safely evaluate a math expression string. Returns null on invalid input.
 */
function evalMath(raw) {
    let expr = String(raw || "").trim()
    if (expr.length === 0) return null

    const pctOf = expr.match(/^([0-9.]+)\s*%\s*(?:of|\*)\s*([0-9.]+)$/i)
    if (pctOf) {
        const v = (parseFloat(pctOf[1]) / 100) * parseFloat(pctOf[2])
        if (isFinite(v)) return formatNum(v)
    }

    expr = expr.replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-")
    expr = expr.replace(/\bpi\b/gi, String(Math.PI)).replace(/\be\b/gi, String(Math.E))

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
        const fnMatch = expr.slice(pos).match(/^(sqrt|abs|sin|cos|tan|log|ln|round|floor|ceil)\s*\(/i)
        if (fnMatch) {
            const fn = fnMatch[1].toLowerCase(); pos += fnMatch[0].length
            const arg = parseExpr(); skip()
            if (arg === null || expr[pos] !== ")") return null
            pos++
            if (fn === "sqrt") return Math.sqrt(arg)
            if (fn === "abs") return Math.abs(arg)
            if (fn === "sin") return Math.sin(arg)
            if (fn === "cos") return Math.cos(arg)
            if (fn === "tan") return Math.tan(arg)
            if (fn === "log") return Math.log10(arg)
            if (fn === "ln") return Math.log(arg)
            if (fn === "round") return Math.round(arg)
            if (fn === "floor") return Math.floor(arg)
            if (fn === "ceil") return Math.ceil(arg)
        }
        const numMatch = expr.slice(pos).match(/^(?:\d+\.?\d*|\.\d+)/)
        if (numMatch) { pos += numMatch[0].length; return parseFloat(numMatch[0]) }
        return null
    }

    const res = parseExpr(); skip()
    if (res === null || pos !== expr.length || !isFinite(res)) return null
    return formatNum(res)
}
