.pragma library

// Zero-allocation typo-tolerant fuzzy matcher for Spotlight!
// Reuses 3 module-level scratch arrays and rejects impossible words in O(1)
// via a 26-bit ASCII letter bitmask before running Damerau-Levenshtein.

let _prev2 = new Array(64)
let _prev = new Array(64)
let _cur = new Array(64)

function asciiMask(s) {
    let m = 0
    for (let i = 0; i < s.length; i++) {
        const c = s.charCodeAt(i)
        if (c >= 97 && c <= 122) m |= (1 << (c - 97))
    }
    return m
}

function popcount(v) {
    v = v - ((v >>> 1) & 0x55555555)
    v = (v & 0x33333333) + ((v >>> 2) & 0x33333333)
    return (((v + (v >>> 4)) & 0x0F0F0F0F) * 0x01010101) >>> 24
}

function damerauMax(a, b, maxD) {
    const la = a.length
    const lb = b.length
    if (Math.abs(la - lb) > maxD) return maxD + 1
    if (la === 0) return lb
    if (lb === 0) return la

    const need = lb + 1
    if (_prev.length < need) {
        _prev2 = new Array(need)
        _prev = new Array(need)
        _cur = new Array(need)
    }
    const prev2 = _prev2
    const prev = _prev
    const cur = _cur
    for (let j = 0; j <= lb; j++) prev[j] = j

    for (let i = 1; i <= la; i++) {
        cur[0] = i
        let rowMin = cur[0]
        const ca = a.charCodeAt(i - 1)
        const caPrev = i > 1 ? a.charCodeAt(i - 2) : -1
        for (let j = 1; j <= lb; j++) {
            const cb = b.charCodeAt(j - 1)
            const cost = ca === cb ? 0 : 1
            let val = prev[j] + 1
            const ins = cur[j - 1] + 1
            const sub = prev[j - 1] + cost
            if (ins < val) val = ins
            if (sub < val) val = sub
            if (i > 1 && j > 1 && ca === b.charCodeAt(j - 2) && caPrev === cb) {
                const tr = prev2[j - 2] + 1
                if (tr < val) val = tr
            }
            cur[j] = val
            if (val < rowMin) rowMin = val
        }
        if (rowMin > maxD) return maxD + 1
        for (let k = 0; k <= lb; k++) {
            prev2[k] = prev[k]
            prev[k] = cur[k]
        }
    }
    return prev[lb]
}

function isSubseq(term, text) {
    let ti = 0
    const tl = term.length
    const xl = text.length
    for (let i = 0; i < xl && ti < tl; i++) {
        if (text.charCodeAt(i) === term.charCodeAt(ti)) ti++
    }
    return ti === tl
}

function scoreTerm(term, hay, tokens) {
    if (!term || !hay) return 0
    const tl = term.length

    const pos = hay.indexOf(term)
    if (pos === 0) return 120
    if (pos > 0) {
        const prev = hay.charCodeAt(pos - 1)
        const wordStart = prev === 32 || prev === 45 || prev === 95 || prev === 44 || prev === 46 || prev === 47
        return wordStart ? 100 : 76
    }

    if (tl < 3) return 0

    const maxD = tl >= 6 ? 2 : 1
    const words = tokens || hay.split(/[\s,._\-\/]+/)
    const masks = words._masks || null
    const tMask = asciiMask(term)
    let best = 0

    for (let i = 0; i < words.length; i++) {
        const w = words[i]
        if (!w) continue
        if (masks && popcount(tMask & ~masks[i]) > maxD) continue
        if (Math.abs(w.length - tl) <= maxD) {
            const d = damerauMax(term, w, maxD)
            if (d <= maxD) {
                const s = d === 1 ? 58 : 42
                if (s > best) best = s
                if (best >= 58) return best
            }
        }
        if (w.length > tl && tl >= 4) {
            const dPref = damerauMax(term, w.slice(0, tl), 1)
            if (dPref <= 1) {
                if (50 > best) best = 50
            }
        }
    }
    if (best > 0) return best

    if (tl >= 3 && tl <= 8) {
        for (let j = 0; j < words.length; j++) {
            const w = words[j]
            if (w && w.length >= tl && w.length <= tl + 4 && w.charCodeAt(0) === term.charCodeAt(0)) {
                if (masks && (tMask & ~masks[j]) !== 0) continue
                if (isSubseq(term, w)) return 28
            }
        }
    }
    return 0
}

function acronymScore(term, tokens) {
    if (!term || !tokens || tokens.length < 2 || term.length < 2 || term.length > 6) return 0
    let ac = ""
    for (let i = 0; i < tokens.length; i++) {
        if (tokens[i] && tokens[i].length > 0) ac += tokens[i][0]
    }
    if (ac === term) return 110
    if (ac.indexOf(term) === 0) return 90
    return 0
}

function frecencyBoost(entry, query, nowMs) {
    if (!entry) return 0
    const count = Number(entry.count) || 0
    if (count <= 0) return 0
    const ageHours = Math.max(0, ((Number(nowMs) || Date.now()) - (Number(entry.lastTs) || 0)) / 3600000)
    const decay = ageHours < 1 ? 2.0 : (ageHours < 24 ? 1.4 : (ageHours < 168 ? 1.0 : 0.6))
    let boost = Math.min(80, Math.round(Math.log(count + 1) * 18 * decay))
    const q = String(query || "").trim().toLowerCase()
    if (q && entry.q && entry.q[q]) {
        boost += Math.min(90, Number(entry.q[q]) * 22)
    }
    return boost
}

function scoreAll(terms, hay, tokens) {
    if (!terms || terms.length === 0) return 1
    const words = tokens || hay.split(/[\s,._\-\/]+/)
    if (terms.length === 1) {
        const ac = acronymScore(terms[0], words)
        const base = scoreTerm(terms[0], hay, words)
        return Math.max(ac, base)
    }
    let total = 0
    for (let i = 0; i < terms.length; i++) {
        const s = scoreTerm(terms[i], hay, words)
        if (s <= 0) return 0
        total += s
    }
    return total
}

function tokenize(str) {
    if (!str) return []
    const words = String(str).toLowerCase().split(/[\s,._\-\/]+/).filter(Boolean)
    const masks = new Array(words.length)
    for (let i = 0; i < words.length; i++) masks[i] = asciiMask(words[i])
    words._masks = masks
    return words
}
