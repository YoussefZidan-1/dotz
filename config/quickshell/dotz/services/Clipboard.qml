pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.theme
import "../utils/crypto.js" as Crypto

// Persistent all-days clipboard history & password-protected Favorites vault
// saved to ~/.local/share/dotz/clipboard.json.
// - Never auto-deletes entries across reboots
// - Favorited items are pinned forever (exempt from maxEntries safety cap)
// - Locked items store only a salted SHA-256 hash (zero plaintext password stored)
// - Automatically re-locks unlocked entries when Spotlight closes
// - Smart link preview photo fetcher (og:image / twitter:image / favicon)
Singleton {
    id: root

    property int nextId: 1
    property bool loaded: false
    property string lastText: ""
    property int pendingPreviewId: -1
    property var unlockedIds: ({})    // id -> true (RAM only, wiped on close!)
    property var unlockedTexts: ({})  // id -> decrypted plaintext (RAM only, wiped on close!)
    property var failedPreviewIds: ({})
    property string _entropyPool: ""
    property string _lastSecretCopied: ""
    property int unlockVersion: 0

    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string storePath: storeDir + "/clipboard.json"
    readonly property string vaultBin: Qt.resolvedUrl("../scripts/dotz-vault/dotz-vault").toString().replace(/^file:\/\//, "")
    readonly property string previewScript: Qt.resolvedUrl("../scripts/fetch-link-preview.py").toString().replace(/^file:\/\//, "")
    readonly property int maxEntries: Config.clipboardMaxEntries
    property bool vaultBusy: false
    property var _vaultJob: null

    Process {
        id: vaultProc
        property string pendingInput: ""
        stdinEnabled: false
        onStarted: {
            if (vaultProc.pendingInput.length > 0) {
                vaultProc.write(vaultProc.pendingInput)
                vaultProc.pendingInput = ""
            }
            vaultProc.stdinEnabled = false
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const job = root._vaultJob
                root._vaultJob = null
                root.vaultBusy = false
                if (!job) return
                const raw = (this.text || "").trim()
                let res = null
                try { res = JSON.parse(raw) } catch (e) { res = null }
                job.done(res || { ok: false, error: "vault_exec_failed" })
            }
        }
    }

    function _runVault(mode, payloadObj, doneCb) {
        if (vaultProc.running) {
            if (doneCb) doneCb({ ok: false, error: "busy" })
            return
        }
        root.vaultBusy = true
        root._vaultJob = { mode: mode, done: doneCb }
        vaultProc.pendingInput = JSON.stringify(payloadObj)
        vaultProc.stdinEnabled = true
        vaultProc.command = [root.vaultBin, mode]
        vaultProc.running = true
    }

    property alias model: clipModel
    ListModel { id: clipModel }

    // Delegated to pure-JS utils/crypto.js (FIPS 180-4 SHA-256 + stretched KDF + CTR-MAC cipher)
    function sha256(str) { return Crypto.sha256(str) }
    function stretchKey(pw, salt) { return Crypto.stretchKey(pw, salt, 2000) }
    function randomSalt() {
        const chunk = root._entropyPool.length >= 32 ? root._entropyPool.slice(0, 32) : ""
        if (chunk.length === 32) root._entropyPool = root._entropyPool.slice(32)
        if (root._entropyPool.length < 64 && !rngProc.running) rngProc.running = true
        return Crypto.randomSalt(chunk)
    }

    // Seed CSPRNG pool from /dev/urandom asynchronously
    Process {
        id: rngProc
        command: ["od", "-An", "-tx1", "-N", "128", "/dev/urandom"]
        stdout: StdioCollector {
            onStreamFinished: {
                const hex = (this.text || "").replace(/[^0-9a-f]/gi, "").toLowerCase()
                if (hex.length >= 32) root._entropyPool += hex
            }
        }
    }

    // Pipe copied text directly to wl-copy via Process stdin so secrets never appear
    // in /proc/<pid>/cmdline or /proc/<pid>/environ and large copies never hit E2BIG.
    Process {
        id: copyProc
        property string pendingText: ""
        stdinEnabled: false
        command: ["wl-copy"]
        onStarted: {
            if (copyProc.pendingText.length > 0) {
                copyProc.write(copyProc.pendingText)
                copyProc.pendingText = ""
            }
            copyProc.stdinEnabled = false
        }
        onExited: {
            copyProc.pendingText = ""
            copyProc.stdinEnabled = false
        }
    }

    Timer {
        id: secretClearTimer
        interval: Math.max(5000, Config.clipboardSecretClearMs)
        onTriggered: {
            if (root._lastSecretCopied.length > 0 && root.lastText === root._lastSecretCopied) {
                root._lastSecretCopied = ""
                root.lastText = ""
                Quickshell.execDetached(["wl-copy", "--clear"])
            }
        }
    }

    FileView {
        id: storeFile
        path: root.storePath
        blockLoading: true
        printErrors: false
        onLoaded: root.loadFromDisk()
        onLoadFailed: {
            root.loaded = true
            Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        }
    }

    Process {
        id: watcher
        running: true
        command: ["wl-paste", "--type", "text", "--watch", "sh", "-c", "printf '__DOTZ_CLIP__\\n'"]
        stdout: SplitParser {
            onRead: (line) => {
                if (line.indexOf("__DOTZ_CLIP__") >= 0 && !readProc.running) {
                    readProc.running = true
                }
            }
        }
    }

    Process {
        id: readProc
        command: ["wl-paste", "--no-newline", "--type", "text/plain"]
        stdout: StdioCollector {
            onStreamFinished: {
                const txt = text || ""
                if (txt.trim().length > 0) root.record(txt)
            }
        }
    }

    property var previewQueue: []
    Process {
        id: previewProc
        stdout: StdioCollector {
            onStreamFinished: {
                const path = (text || "").trim()
                const id = root.pendingPreviewId
                root.pendingPreviewId = -1
                if (path.length > 0 && id >= 0) {
                    const idx = root.indexOfId(id)
                    if (idx >= 0) {
                        clipModel.setProperty(idx, "previewPath", path)
                        root.persist()
                    }
                } else if (id >= 0) {
                    root.failedPreviewIds[id] = true
                }
                root.pumpPreviewQueue()
            }
        }
        onExited: (code) => {
            if (code !== 0 && root.pendingPreviewId >= 0) {
                root.failedPreviewIds[root.pendingPreviewId] = true
                root.pendingPreviewId = -1
            }
            if (!previewProc.running && root.previewQueue.length > 0) {
                previewPumpTimer.restart()
            }
        }
    }

    Timer {
        id: previewPumpTimer
        interval: 250
        onTriggered: root.pumpPreviewQueue()
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        if (!rngProc.running) rngProc.running = true
        if (!root.loaded) root.loadFromDisk()
        if (!readProc.running) readProc.running = true
    }

    function isUrl(s) {
        return /^(?:https?:\/\/|www\.)[^\s]+$/i.test(String(s || "").trim())
    }

    function extractDomain(u) {
        const s = String(u || "").trim()
        const norm = s.toLowerCase().startsWith("www.") ? ("https://" + s) : s
        const m = norm.match(/^https?:\/\/([^\/\s?#]+)/i)
        return m ? m[1].replace(/^www\./i, "") : ""
    }

    function formatStamp(d) {
        const today = Qt.formatDate(new Date(), "yyyy-MM-dd")
        const dk = Qt.formatDate(d, "yyyy-MM-dd")
        const tm = Qt.formatTime(d, "HH:mm")
        return dk === today ? ("TODAY " + tm) : (Qt.formatDate(d, "MMM d").toUpperCase() + " " + tm)
    }

    function loadFromDisk() {
        if (root.loaded) return
        root.loaded = true
        const raw = storeFile.text()
        if (!raw || raw.trim().length === 0) return
        try {
            const data = JSON.parse(raw)
            clipModel.clear()
            const items = Array.isArray(data.items) ? data.items : []
            let maxId = 0
            for (let i = 0; i < items.length; i++) {
                const it = items[i]
                const id = Number(it.id) || (i + 1)
                if (id > maxId) maxId = id
                const txt = String(it.text || "")
                const urlFlag = !!it.isUrl || root.isUrl(txt)
                const prev = String(it.previewPath || "")
                const vVer = Number(it.vaultVersion) || 0
                const locked = !!it.locked && (vVer >= 2 ? String(it.cipherHex || "").length > 0 : String(it.lockHash || "").length > 0)
                clipModel.append({
                    id: id,
                    text: locked ? "" : txt,
                    cipherHex: String(it.cipherHex || ""),
                    cipherNonce: String(it.cipherNonce || ""),
                    cipherMac: String(it.cipherMac || ""),
                    kdfRounds: Number(it.kdfRounds) || 0,
                    vaultVersion: vVer,
                    vaultOps: Number(it.vaultOps) || 0,
                    vaultMem: Number(it.vaultMem) || 0,
                    legacyText: (locked && !it.cipherHex && txt.length > 0) ? txt : "",
                    stamp: String(it.stamp || ""),
                    isUrl: urlFlag,
                    domain: String(it.domain || (urlFlag ? root.extractDomain(txt) : "")),
                    previewPath: prev,
                    favorite: !!it.favorite,
                    locked: locked,
                    lockSalt: String(it.lockSalt || ""),
                    lockHash: String(it.lockHash || "")
                })
                if (Config.clipboardLinkPreviews && urlFlag && !locked && (prev.length === 0 || !prev.endsWith("-v3.png")) && root.previewQueue.length < 40) {
                    root.previewQueue.push({ id: id, url: txt.trim() })
                }
            }
            root.nextId = Math.max(Number(data.nextId) || 1, maxId + 1)
            if (clipModel.count > 0) root.lastText = clipModel.get(0).text
            root.pumpPreviewQueue()
        } catch (e) {
            console.warn("dotz: could not parse clipboard.json:", e)
        }
    }

    function persist() {
        const items = []
        for (let i = 0; i < clipModel.count; i++) {
            const r = clipModel.get(i)
            const locked = !!r.locked
            items.push({
                id: r.id,
                text: locked ? (r.cipherHex ? "" : String(r.legacyText || "")) : r.text,
                cipherHex: locked ? String(r.cipherHex || "") : "",
                cipherNonce: locked ? String(r.cipherNonce || "") : "",
                cipherMac: locked ? String(r.cipherMac || "") : "",
                kdfRounds: locked ? (Number(r.kdfRounds) || 0) : 0,
                vaultVersion: locked ? (Number(r.vaultVersion) || 0) : 0,
                vaultOps: locked ? (Number(r.vaultOps) || 0) : 0,
                vaultMem: locked ? (Number(r.vaultMem) || 0) : 0,
                stamp: r.stamp,
                isUrl: r.isUrl,
                domain: r.domain,
                previewPath: r.previewPath,
                favorite: !!r.favorite,
                locked: locked,
                lockSalt: String(r.lockSalt || ""),
                lockHash: String(r.lockHash || "")
            })
        }
        try {
            storeFile.setText(JSON.stringify({ nextId: root.nextId, items: items }, null, 2))
        } catch (e) {
            console.warn("dotz: failed saving clipboard.json:", e)
        }
    }

    function indexOfId(id) {
        for (let i = 0; i < clipModel.count; i++) {
            if (clipModel.get(i).id === id) return i
        }
        return -1
    }

    function isUnlocked(id) {
        return !!root.unlockedIds[String(id)]
    }

    function unlockedText(id) {
        return root.unlockedTexts[String(id)] || ""
    }

    function lockAll() {
        root.unlockedIds = ({})
        root.unlockedTexts = ({})
        root.unlockVersion++
    }

    function _applyV2Cipher(idx, enc) {
        clipModel.setProperty(idx, "text", "")
        clipModel.setProperty(idx, "legacyText", "")
        clipModel.setProperty(idx, "cipherHex", String(enc.cipher || ""))
        clipModel.setProperty(idx, "cipherNonce", String(enc.nonce || ""))
        clipModel.setProperty(idx, "cipherMac", "")
        clipModel.setProperty(idx, "kdfRounds", 0)
        clipModel.setProperty(idx, "vaultVersion", 2)
        clipModel.setProperty(idx, "vaultOps", Number(enc.ops) || 0)
        clipModel.setProperty(idx, "vaultMem", Number(enc.mem) || 0)
        clipModel.setProperty(idx, "favorite", true)
        clipModel.setProperty(idx, "locked", true)
        clipModel.setProperty(idx, "lockSalt", String(enc.salt || ""))
        clipModel.setProperty(idx, "lockHash", "")
        root.persist()
    }

    function lockWithPasswordAsync(id, password, cb) {
        const idx = indexOfId(id)
        const pw = String(password || "")
        if (idx < 0 || pw.length === 0) { if (cb) cb(false, "ENTER A PASSWORD"); return }
        const r = clipModel.get(idx)
        const plain = r.locked ? (root.unlockedTexts[String(id)] || String(r.legacyText || "")) : String(r.text || "")
        root._runVault("encrypt", { password: pw, plaintext: plain }, function(res) {
            if (!res || !res.ok) {
                if (cb) cb(false, "VAULT ERROR")
                return
            }
            const curIdx = indexOfId(id)
            if (curIdx < 0) { if (cb) cb(false, "ITEM REMOVED"); return }
            root._applyV2Cipher(curIdx, res)
            const nextMap = Object.assign({}, root.unlockedIds)
            const nextTxt = Object.assign({}, root.unlockedTexts)
            delete nextMap[String(id)]
            delete nextTxt[String(id)]
            root.unlockedIds = nextMap
            root.unlockedTexts = nextTxt
            root.unlockVersion++
            if (cb) cb(true, "")
        })
    }

    function _upgradeToV2InPlace(id, password, plain) {
        root._runVault("encrypt", { password: password, plaintext: plain }, function(res) {
            if (!res || !res.ok) return
            const curIdx = indexOfId(id)
            if (curIdx < 0) return
            if (!clipModel.get(curIdx).locked) return
            root._applyV2Cipher(curIdx, res)
        })
    }

    function unlockForSessionAsync(id, password, cb) {
        const idx = indexOfId(id)
        if (idx < 0) { if (cb) cb(false, "NOT FOUND"); return }
        const r = clipModel.get(idx)
        if (Number(r.vaultVersion) >= 2) {
            root._runVault("decrypt", {
                password: String(password || ""),
                salt: String(r.lockSalt || ""),
                nonce: String(r.cipherNonce || ""),
                cipher: String(r.cipherHex || ""),
                ops: Number(r.vaultOps) || 0,
                mem: Number(r.vaultMem) || 0
            }, function(res) {
                if (!res || !res.ok) { if (cb) cb(false, "WRONG PASSWORD!"); return }
                const nextMap = Object.assign({}, root.unlockedIds)
                const nextTxt = Object.assign({}, root.unlockedTexts)
                nextMap[String(id)] = true
                nextTxt[String(id)] = String(res.plaintext || "")
                root.unlockedIds = nextMap
                root.unlockedTexts = nextTxt
                root.unlockVersion++
                if (cb) cb(true, "")
            })
            return
        }
        // Legacy v0/v1 entry -> verify with JS fallback, unlock, then auto-upgrade to Argon2id v2!
        const ok = root.unlockForSession(id, password)
        if (!ok) { if (cb) cb(false, "WRONG PASSWORD!"); return }
        const plain = root.unlockedTexts[String(id)] || ""
        root._upgradeToV2InPlace(id, String(password || ""), plain)
        if (cb) cb(true, "")
    }

    function _clearLockFields(idx, plain) {
        clipModel.setProperty(idx, "text", plain)
        clipModel.setProperty(idx, "legacyText", "")
        clipModel.setProperty(idx, "cipherHex", "")
        clipModel.setProperty(idx, "cipherNonce", "")
        clipModel.setProperty(idx, "cipherMac", "")
        clipModel.setProperty(idx, "kdfRounds", 0)
        clipModel.setProperty(idx, "vaultVersion", 0)
        clipModel.setProperty(idx, "vaultOps", 0)
        clipModel.setProperty(idx, "vaultMem", 0)
        clipModel.setProperty(idx, "locked", false)
        clipModel.setProperty(idx, "lockSalt", "")
        clipModel.setProperty(idx, "lockHash", "")
        root.persist()
    }

    function removeLockAsync(id, password, cb) {
        const idx = indexOfId(id)
        if (idx < 0) { if (cb) cb(false, "NOT FOUND"); return }
        const r = clipModel.get(idx)
        if (!r.locked || root.isUnlocked(id)) {
            const ok = root.removeLock(id, password)
            if (cb) cb(ok, ok ? "" : "WRONG PASSWORD!")
            return
        }
        if (Number(r.vaultVersion) >= 2) {
            root._runVault("decrypt", {
                password: String(password || ""),
                salt: String(r.lockSalt || ""),
                nonce: String(r.cipherNonce || ""),
                cipher: String(r.cipherHex || ""),
                ops: Number(r.vaultOps) || 0,
                mem: Number(r.vaultMem) || 0
            }, function(res) {
                if (!res || !res.ok) { if (cb) cb(false, "WRONG PASSWORD!"); return }
                const curIdx = indexOfId(id)
                if (curIdx < 0) { if (cb) cb(false, "NOT FOUND"); return }
                root._clearLockFields(curIdx, String(res.plaintext || ""))
                const nextMap = Object.assign({}, root.unlockedIds)
                const nextTxt = Object.assign({}, root.unlockedTexts)
                delete nextMap[String(id)]
                delete nextTxt[String(id)]
                root.unlockedIds = nextMap
                root.unlockedTexts = nextTxt
                root.unlockVersion++
                if (cb) cb(true, "")
            })
            return
        }
        const ok = root.removeLock(id, password)
        if (cb) cb(ok, ok ? "" : "WRONG PASSWORD!")
    }

    function lockWithPassword(id, password) {
        const idx = indexOfId(id)
        const pw = String(password || "")
        if (idx < 0 || pw.length === 0) return false
        const r = clipModel.get(idx)
        const plain = r.locked ? (root.unlockedTexts[String(id)] || String(r.legacyText || "")) : String(r.text || "")
        const salt = root.randomSalt()
        const nonce = root.randomSalt()
        if (!salt || !nonce) {
            Notifs.pushTest("VAULT", "SEEDING ENTROPY", "Please try locking again in a moment.", 1)
            return false
        }
        const keyHex = root.stretchKey(pw, salt)
        const enc = Crypto.encryptText(plain, keyHex, nonce)
        const verifier = root.sha256("verify:" + keyHex)
        clipModel.setProperty(idx, "text", "")
        clipModel.setProperty(idx, "legacyText", "")
        clipModel.setProperty(idx, "cipherHex", enc.cipherHex)
        clipModel.setProperty(idx, "cipherNonce", nonce)
        clipModel.setProperty(idx, "cipherMac", enc.macHex)
        clipModel.setProperty(idx, "kdfRounds", 2000)
        clipModel.setProperty(idx, "favorite", true)   // auto-save locked items in Favorites forever!
        clipModel.setProperty(idx, "locked", true)
        clipModel.setProperty(idx, "lockSalt", salt)
        clipModel.setProperty(idx, "lockHash", verifier)
        const nextMap = Object.assign({}, root.unlockedIds)
        const nextTxt = Object.assign({}, root.unlockedTexts)
        delete nextMap[String(id)]
        delete nextTxt[String(id)]
        root.unlockedIds = nextMap
        root.unlockedTexts = nextTxt
        root.unlockVersion++
        root.persist()
        return true
    }

    function _deriveAndVerify(r, password) {
        if (!r || !r.locked || !r.lockHash) return { ok: true, keyHex: "", legacy: false }
        const salt = String(r.lockSalt || "")
        const pw = String(password || "")
        const rounds = Number(r.kdfRounds) || 0
        if (rounds > 0) {
            const keyHex = Crypto.stretchKey(pw, salt, rounds)
            return { ok: root.sha256("verify:" + keyHex) === String(r.lockHash), keyHex: keyHex, legacy: false }
        }
        // Legacy single-round SHA-256 verification (auto-migrated on unlock!)
        const ok = root.sha256(salt + ":" + pw) === String(r.lockHash)
        return { ok: ok, keyHex: "", legacy: true }
    }

    function verifyPassword(id, password) {
        const idx = indexOfId(id)
        if (idx < 0) return false
        return root._deriveAndVerify(clipModel.get(idx), password).ok
    }

    function unlockForSession(id, password) {
        const idx = indexOfId(id)
        if (idx < 0) return false
        const r = clipModel.get(idx)
        const res = root._deriveAndVerify(r, password)
        if (!res.ok) return false
        let plain = ""
        if (r.cipherHex) {
            const dec = Crypto.decryptText(r.cipherHex, res.keyHex, r.cipherNonce, r.cipherMac)
            if (dec === null) return false
            plain = dec
        } else {
            plain = String(r.legacyText || r.text || "")
            // Transparently upgrade legacy plaintext vault entry to encrypted format when CSPRNG is ready!
            const salt = root.randomSalt()
            const nonce = root.randomSalt()
            if (salt && nonce) {
                const keyHex = root.stretchKey(password, salt)
                const enc = Crypto.encryptText(plain, keyHex, nonce)
                clipModel.setProperty(idx, "text", "")
                clipModel.setProperty(idx, "legacyText", "")
                clipModel.setProperty(idx, "cipherHex", enc.cipherHex)
                clipModel.setProperty(idx, "cipherNonce", nonce)
                clipModel.setProperty(idx, "cipherMac", enc.macHex)
                clipModel.setProperty(idx, "kdfRounds", 2000)
                clipModel.setProperty(idx, "lockSalt", salt)
                clipModel.setProperty(idx, "lockHash", root.sha256("verify:" + keyHex))
                root.persist()
            }
        }
        const nextMap = Object.assign({}, root.unlockedIds)
        const nextTxt = Object.assign({}, root.unlockedTexts)
        nextMap[String(id)] = true
        nextTxt[String(id)] = plain
        root.unlockedIds = nextMap
        root.unlockedTexts = nextTxt
        root.unlockVersion++
        return true
    }

    function removeLock(id, password) {
        const idx = indexOfId(id)
        if (idx < 0) return false
        const r = clipModel.get(idx)
        let plain = ""
        if (r.locked) {
            if (root.isUnlocked(id)) {
                plain = root.unlockedTexts[String(id)] || String(r.legacyText || "")
            } else {
                const res = root._deriveAndVerify(r, password)
                if (!res.ok) return false
                plain = r.cipherHex ? (Crypto.decryptText(r.cipherHex, res.keyHex, r.cipherNonce, r.cipherMac) || "") : String(r.legacyText || r.text || "")
            }
        }
        clipModel.setProperty(idx, "text", plain)
        clipModel.setProperty(idx, "legacyText", "")
        clipModel.setProperty(idx, "cipherHex", "")
        clipModel.setProperty(idx, "cipherNonce", "")
        clipModel.setProperty(idx, "cipherMac", "")
        clipModel.setProperty(idx, "kdfRounds", 0)
        clipModel.setProperty(idx, "vaultVersion", 0)
        clipModel.setProperty(idx, "vaultOps", 0)
        clipModel.setProperty(idx, "vaultMem", 0)
        clipModel.setProperty(idx, "locked", false)
        clipModel.setProperty(idx, "lockSalt", "")
        clipModel.setProperty(idx, "lockHash", "")
        const nextMap = Object.assign({}, root.unlockedIds)
        const nextTxt = Object.assign({}, root.unlockedTexts)
        delete nextMap[String(id)]
        delete nextTxt[String(id)]
        root.unlockedIds = nextMap
        root.unlockedTexts = nextTxt
        root.unlockVersion++
        root.persist()
        return true
    }

    function toggleFavorite(id) {
        const idx = indexOfId(id)
        if (idx < 0) return
        const r = clipModel.get(idx)
        // Don't accidentally un-favorite a locked item without removing its lock first
        if (r.locked && r.favorite) return
        clipModel.setProperty(idx, "favorite", !r.favorite)
        root.persist()
    }

    function pumpPreviewQueue() {
        if (!Config.clipboardLinkPreviews || previewProc.running || root.previewQueue.length === 0) return
        const job = root.previewQueue.shift()
        if (!job) return
        root.pendingPreviewId = job.id
        previewProc.command = ["python3", root.previewScript, job.url]
        previewProc.running = true
    }

    function refreshMissingPreviews() {
        if (!Config.clipboardLinkPreviews) return
        const queued = ({})
        for (let q = 0; q < root.previewQueue.length; q++) queued[root.previewQueue[q].id] = true
        for (let i = 0; i < clipModel.count && root.previewQueue.length < 40; i++) {
            const r = clipModel.get(i)
            const prev = String(r.previewPath || "")
            if (r.isUrl && !r.locked && !queued[r.id] && !root.failedPreviewIds[r.id] && (prev.length === 0 || !prev.endsWith("-v3.png"))) {
                root.previewQueue.push({ id: r.id, url: String(r.text || "").trim() })
            }
        }
        root.pumpPreviewQueue()
    }

    function record(rawText) {
        const txt = String(rawText || "")
        if (txt.trim().length === 0) return
        if (txt === root.lastText) return
        root.lastText = txt

        // If already in history, bump it to the top while preserving favorite/lock/preview!
        let existingPreview = ""
        let existingFav = false
        let existingLocked = false
        let existingSalt = ""
        let existingHash = ""
        for (let i = 0; i < clipModel.count; i++) {
            const cur = clipModel.get(i)
            if (cur.text === txt) {
                existingPreview = cur.previewPath
                existingFav = !!cur.favorite
                existingLocked = !!cur.locked
                existingSalt = String(cur.lockSalt || "")
                existingHash = String(cur.lockHash || "")
                clipModel.remove(i)
                break
            }
        }

        const id = root.nextId++
        const urlFlag = root.isUrl(txt)
        const dom = urlFlag ? root.extractDomain(txt) : ""
        clipModel.insert(0, {
            id: id,
            text: existingLocked ? "" : txt,
            cipherHex: "",
            cipherNonce: "",
            cipherMac: "",
            kdfRounds: 0,
            vaultVersion: 0,
            vaultOps: 0,
            vaultMem: 0,
            legacyText: "",
            stamp: root.formatStamp(new Date()),
            isUrl: urlFlag,
            domain: dom,
            previewPath: existingPreview,
            favorite: existingFav,
            locked: existingLocked,
            lockSalt: existingSalt,
            lockHash: existingHash
        })

        // Never evict favorited or locked items!
        if (clipModel.count > root.maxEntries) {
            for (let j = clipModel.count - 1; j >= 0 && clipModel.count > root.maxEntries; j--) {
                const rr = clipModel.get(j)
                if (!rr.favorite && !rr.locked) clipModel.remove(j)
            }
        }

        if (urlFlag && !existingLocked && existingPreview.length === 0) {
            root.previewQueue.push({ id: id, url: txt.trim() })
            root.pumpPreviewQueue()
        }
        root.persist()
    }

    function copyText(txt, label, isSecret) {
        const s = String(txt || "")
        if (s.length === 0) return
        root.lastText = s
        if (copyProc.running) copyProc.running = false
        copyProc.pendingText = s
        copyProc.stdinEnabled = true
        copyProc.running = true
        if (isSecret) {
            root._lastSecretCopied = s
            secretClearTimer.restart()
            Notifs.pushTest("VAULT", "COPIED SECRET", "Copied to clipboard (auto-clears in " + Math.round(Config.clipboardSecretClearMs / 1000) + "s).", 1)
        } else if (label) {
            secretClearTimer.stop()
            root._lastSecretCopied = ""
            Notifs.pushTest("COPIED", label, s.length > 72 ? s.slice(0, 72) + "..." : s, 1)
        }
    }

    function removeEntry(id) {
        const idx = indexOfId(id)
        if (idx < 0) return
        const r = clipModel.get(idx)
        // Require unlocking before deleting locked vault items
        if (r.locked && !root.isUnlocked(id)) return
        if (idx === 0) root.lastText = ""
        clipModel.remove(idx)
        const nextMap = Object.assign({}, root.unlockedIds)
        delete nextMap[String(id)]
        root.unlockedIds = nextMap
        root.unlockVersion++
        root.persist()
    }

    function clearAll() {
        // Preserve favorites & locked vault entries when clearing general clipboard history!
        for (let i = clipModel.count - 1; i >= 0; i--) {
            const r = clipModel.get(i)
            if (!r.favorite && !r.locked) clipModel.remove(i)
        }
        root.lastText = clipModel.count > 0 ? clipModel.get(0).text : ""
        root.persist()
    }
}
