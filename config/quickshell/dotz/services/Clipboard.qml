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
    property int unlockVersion: 0

    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string storePath: storeDir + "/clipboard.json"
    readonly property string previewScript: Qt.resolvedUrl("../scripts/fetch-link-preview.py").toString().replace(/^file:\/\//, "")
    readonly property int maxEntries: Config.clipboardMaxEntries

    property alias model: clipModel
    ListModel { id: clipModel }

    // Delegated to pure-JS utils/crypto.js (FIPS 180-4 SHA-256 + 128-bit salt)
    function sha256(str) { return Crypto.sha256(str) }
    function randomSalt() { return Crypto.randomSalt() }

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
                }
                root.pumpPreviewQueue()
            }
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.storeDir])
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
                const locked = !!it.locked && String(it.lockHash || "").length > 0
                clipModel.append({
                    id: id,
                    text: txt,
                    stamp: String(it.stamp || ""),
                    isUrl: urlFlag,
                    domain: String(it.domain || (urlFlag ? root.extractDomain(txt) : "")),
                    previewPath: prev,
                    favorite: !!it.favorite,
                    locked: locked,
                    lockSalt: String(it.lockSalt || ""),
                    lockHash: String(it.lockHash || "")
                })
                if (urlFlag && !locked && (prev.length === 0 || !prev.endsWith("-v3.png")) && root.previewQueue.length < 40) {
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
            items.push({
                id: r.id,
                text: r.text,
                stamp: r.stamp,
                isUrl: r.isUrl,
                domain: r.domain,
                previewPath: r.previewPath,
                favorite: !!r.favorite,
                locked: !!r.locked,
                lockSalt: String(r.lockSalt || ""),
                lockHash: String(r.lockHash || "")
            })
        }
        try {
            Quickshell.execDetached(["mkdir", "-p", root.storeDir])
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

    function lockAll() {
        root.unlockedIds = ({})
        root.unlockVersion++
    }

    function lockWithPassword(id, password) {
        const idx = indexOfId(id)
        const pw = String(password || "")
        if (idx < 0 || pw.length === 0) return false
        const salt = root.randomSalt()
        const hash = root.sha256(salt + ":" + pw)
        clipModel.setProperty(idx, "favorite", true)   // auto-save locked items in Favorites forever!
        clipModel.setProperty(idx, "locked", true)
        clipModel.setProperty(idx, "lockSalt", salt)
        clipModel.setProperty(idx, "lockHash", hash)
        const nextMap = Object.assign({}, root.unlockedIds)
        delete nextMap[String(id)]
        root.unlockedIds = nextMap
        root.unlockVersion++
        root.persist()
        return true
    }

    function verifyPassword(id, password) {
        const idx = indexOfId(id)
        if (idx < 0) return false
        const r = clipModel.get(idx)
        if (!r.locked || !r.lockHash) return true
        return root.sha256(String(r.lockSalt || "") + ":" + String(password || "")) === String(r.lockHash)
    }

    function unlockForSession(id, password) {
        if (!root.verifyPassword(id, password)) return false
        const nextMap = Object.assign({}, root.unlockedIds)
        nextMap[String(id)] = true
        root.unlockedIds = nextMap
        root.unlockVersion++
        return true
    }

    function removeLock(id, password) {
        const idx = indexOfId(id)
        if (idx < 0) return false
        const r = clipModel.get(idx)
        if (r.locked && !root.isUnlocked(id) && !root.verifyPassword(id, password)) return false
        clipModel.setProperty(idx, "locked", false)
        clipModel.setProperty(idx, "lockSalt", "")
        clipModel.setProperty(idx, "lockHash", "")
        const nextMap = Object.assign({}, root.unlockedIds)
        delete nextMap[String(id)]
        root.unlockedIds = nextMap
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
        if (previewProc.running || root.previewQueue.length === 0) return
        const job = root.previewQueue.shift()
        if (!job) return
        root.pendingPreviewId = job.id
        previewProc.command = ["python3", root.previewScript, job.url]
        previewProc.running = true
    }

    function refreshMissingPreviews() {
        const queued = ({})
        for (let q = 0; q < root.previewQueue.length; q++) queued[root.previewQueue[q].id] = true
        for (let i = 0; i < clipModel.count && root.previewQueue.length < 40; i++) {
            const r = clipModel.get(i)
            const prev = String(r.previewPath || "")
            if (r.isUrl && !r.locked && !queued[r.id] && (prev.length === 0 || !prev.endsWith("-v3.png"))) {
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
            text: txt,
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
        Quickshell.execDetached(["wl-copy", "--", s])
        if (isSecret) {
            Notifs.pushTest("VAULT", "COPIED SECRET", "Copied to clipboard (hidden).", 1)
        } else if (label) {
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
