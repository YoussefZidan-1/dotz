.pragma library

// Pure-JS cryptographic helpers for the Clipboard Favorites vault.
// Provides FIPS 180-4 SHA-256, iterated PBKDF2-style key stretching, and
// SHA-256 counter-mode authenticated XOR encryption so locked vault entries
// are NOT stored as plaintext in clipboard.json.

function utf8Bytes(str) {
    const u = unescape(encodeURIComponent(String(str)))
    const out = []
    for (let i = 0; i < u.length; i++) out.push(u.charCodeAt(i))
    return out
}

function bytesToUtf8(bytes) {
    let s = ""
    for (let i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i] & 0xff)
    return decodeURIComponent(escape(s))
}

function bytesToHex(bytes) {
    let out = ""
    for (let i = 0; i < bytes.length; i++) {
        const h = (bytes[i] & 0xff).toString(16)
        out += h.length === 1 ? "0" + h : h
    }
    return out
}

function hexToBytes(hex) {
    const clean = String(hex || "").trim()
    const out = []
    for (let i = 0; i + 1 < clean.length; i += 2) {
        const v = parseInt(clean.slice(i, i + 2), 16)
        if (isNaN(v)) return null
        out.push(v)
    }
    return out
}

function fallbackEntropyHex(byteLen) {
    const n = Math.max(16, byteLen || 16)
    let seed = Date.now() ^ Math.floor(Math.random() * 0xffffffff)
    let out = ""
    for (let i = 0; out.length < n * 2; i++) {
        seed = (seed + 0x9e3779b9 + i) | 0
        out += sha256(seed + ":" + Math.random() + ":" + Date.now() + ":" + i)
    }
    return out.slice(0, n * 2)
}

/**
 * Derive a stretched hex digest using iterated SHA-256 (default 2000 rounds).
 * Fast enough for interactive unlock in V4 JS while meaningfully slowing brute force.
 */
function stretchKey(password, salt, rounds) {
    const r = Math.max(100, rounds || 2000)
    const saltStr = String(salt || "")
    let cur = sha256(saltStr + ":" + String(password || ""))
    for (let i = 1; i < r; i++) {
        cur = sha256(cur + ":" + saltStr + ":" + i)
    }
    return cur
}

function _keystreamBytes(keyHex, nonceHex, neededLen) {
    const out = []
    let ctr = 0
    while (out.length < neededLen) {
        const blkHex = sha256(keyHex + ":" + nonceHex + ":" + ctr)
        const blk = hexToBytes(blkHex)
        for (let i = 0; i < blk.length && out.length < neededLen; i++) out.push(blk[i])
        ctr++
    }
    return out
}

/**
 * Encrypt plaintext with keyHex (from stretchKey) + nonceHex.
 * Returns { cipherHex, macHex } (Encrypt-then-MAC).
 */
function encryptText(plaintext, keyHex, nonceHex) {
    const pt = utf8Bytes(plaintext)
    const ks = _keystreamBytes(keyHex, nonceHex, pt.length)
    const ct = new Array(pt.length)
    for (let i = 0; i < pt.length; i++) ct[i] = pt[i] ^ ks[i]
    const cipherHex = bytesToHex(ct)
    const macHex = sha256("mac:" + keyHex + ":" + nonceHex + ":" + cipherHex)
    return { cipherHex: cipherHex, macHex: macHex }
}

/**
 * Decrypt cipherHex using keyHex + nonceHex, verifying macHex.
 * Returns decrypted string, or null if authentication/decoding fails.
 */
function decryptText(cipherHex, keyHex, nonceHex, macHex) {
    const expected = sha256("mac:" + keyHex + ":" + nonceHex + ":" + String(cipherHex || ""))
    if (macHex && expected !== String(macHex)) return null
    const ct = hexToBytes(cipherHex)
    if (!ct) return null
    const ks = _keystreamBytes(keyHex, nonceHex, ct.length)
    const pt = new Array(ct.length)
    for (let i = 0; i < ct.length; i++) pt[i] = ct[i] ^ ks[i]
    try {
        return bytesToUtf8(pt)
    } catch (e) {
        return null
    }
}

/**
 * Compute a FIPS 180-4 SHA-256 hex digest for a UTF-8 string.
 * @param {string} str Input string to hash.
 * @returns {string} 64-character lowercase hexadecimal digest.
 */
function sha256(str) {
    function rotr(n, x) { return (x >>> n) | (x << (32 - n)) }
    const utf8 = unescape(encodeURIComponent(String(str)))
    const bytes = []
    for (let i = 0; i < utf8.length; i++) bytes.push(utf8.charCodeAt(i))
    const bitLen = bytes.length * 8
    bytes.push(0x80)
    while ((bytes.length % 64) !== 56) bytes.push(0)
    const hi = Math.floor(bitLen / 0x100000000)
    const lo = bitLen >>> 0
    for (let i = 3; i >= 0; i--) bytes.push((hi >>> (i * 8)) & 0xff)
    for (let i = 3; i >= 0; i--) bytes.push((lo >>> (i * 8)) & 0xff)

    const K = [
        0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
        0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
        0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
        0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
        0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
        0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
        0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
        0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
    ]
    let H0 = 0x6a09e667, H1 = 0xbb67ae85, H2 = 0x3c6ef372, H3 = 0xa54ff53a
    let H4 = 0x510e527f, H5 = 0x9b05688c, H6 = 0x1f83d9ab, H7 = 0x5be0cd19

    const W = new Array(64)
    for (let off = 0; off < bytes.length; off += 64) {
        for (let t = 0; t < 16; t++) {
            W[t] = (bytes[off + t * 4] << 24) | (bytes[off + t * 4 + 1] << 16) | (bytes[off + t * 4 + 2] << 8) | bytes[off + t * 4 + 3]
        }
        for (let t = 16; t < 64; t++) {
            const s0 = rotr(7, W[t - 15]) ^ rotr(18, W[t - 15]) ^ (W[t - 15] >>> 3)
            const s1 = rotr(17, W[t - 2]) ^ rotr(19, W[t - 2]) ^ (W[t - 2] >>> 10)
            W[t] = (W[t - 16] + s0 + W[t - 7] + s1) | 0
        }
        let a = H0, b = H1, c = H2, d = H3, e = H4, f = H5, g = H6, h = H7
        for (let t = 0; t < 64; t++) {
            const S1 = rotr(6, e) ^ rotr(11, e) ^ rotr(25, e)
            const ch = (e & f) ^ ((~e) & g)
            const temp1 = (h + S1 + ch + K[t] + W[t]) | 0
            const S0 = rotr(2, a) ^ rotr(13, a) ^ rotr(22, a)
            const maj = (a & b) ^ (a & c) ^ (b & c)
            const temp2 = (S0 + maj) | 0
            h = g; g = f; f = e; e = (d + temp1) | 0
            d = c; c = b; b = a; a = (temp1 + temp2) | 0
        }
        H0 = (H0 + a) | 0; H1 = (H1 + b) | 0; H2 = (H2 + c) | 0; H3 = (H3 + d) | 0
        H4 = (H4 + e) | 0; H5 = (H5 + f) | 0; H6 = (H6 + g) | 0; H7 = (H7 + h) | 0
    }
    return [H0, H1, H2, H3, H4, H5, H6, H7].map(x => (x >>> 0).toString(16).padStart(8, "0")).join("")
}

/**
 * Generate a 128-bit random hexadecimal salt string.
 * Uses optional CSPRNG entropy (e.g. from /dev/urandom) when supplied.
 * @param {string=} entropyHex Optional hex entropy from CSPRNG.
 * @returns {string} 32-character hex salt.
 */
function randomSalt(entropyHex) {
    const clean = String(entropyHex || "").replace(/[^0-9a-f]/gi, "").toLowerCase()
    if (clean.length >= 32) return clean.slice(0, 32)
    return fallbackEntropyHex(16)
}
