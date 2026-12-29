pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.theme
import "../utils/crypto.js" as Crypto
import "../utils/clipUtils.js" as ClipUtils
import "../utils/snippets.js" as Snippets

// Persistent all-days clipboard history (TEXT + IMAGES + RICH LINKS + COLORS + CODE)
// & Argon2id/XChaCha20-Poly1305 password-protected Favorites vault.
// Saved to ~/.local/share/dotz/clipboard.json (images in clipboard-images/, thumbs in cache).
// - Captures text AND images on Wayland via wl-paste watchers (zero binary strings in QML!)
// - Strict favicon vs og:image separation via fetch-link-preview.py --json (v4)
// - Offline OCR indexing via local `tesseract` so screenshots are searchable
// - Smart content classification (url/image/color/code/json/email/path) + secret detection
// - Instant text transforms, clean tracking URLs, QR generation, and safe image pruning
Singleton {
    id: root

    property int nextId: 1
    property bool loaded: false
    property string lastText: ""
    property string _lastImageHash: ""
    property int pendingPreviewId: -1
    property int pendingOcrId: -1
    property var unlockedIds: ({})    // id -> true (RAM only, wiped on close!)
    property var unlockedTexts: ({})  // id -> decrypted plaintext (RAM only, wiped on close!)
    property var failedPreviewIds: ({})
    property string _entropyPool: ""
    property string _lastSecretCopied: ""
    property int unlockVersion: 0
    property int metaVersion: 0
    property var stackIds: []         // ordered FIFO Paste Stack entry IDs
    property int diffMarkId: -1       // Clip A marked for line diff
    property int _ephemeralCounter: 0
    property var _ephemeralIds: ({})  // id -> expireAtMs
    property var snippets: []         // [{ id, trigger, title, body }]
    property bool snippetsLoaded: false
    readonly property string snippetsPath: storeDir + "/snippets.json"
    property string _pendingDirectPaste: ""

    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string storePath: storeDir + "/clipboard.json"
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dotz"
    readonly property string vaultBin: Qt.resolvedUrl("../scripts/dotz-vault/dotz-vault").toString().replace(/^file:\/\//, "")
    readonly property string clipBin: Qt.resolvedUrl("../scripts/dotz-clip/dotz-clip").toString().replace(/^file:\/\//, "")
    readonly property string linkBin: Qt.resolvedUrl("../scripts/dotz-link/dotz-link").toString().replace(/^file:\/\//, "")
    readonly property string previewScript: Qt.resolvedUrl("../scripts/fetch-link-preview.py").toString().replace(/^file:\/\//, "")
    readonly property string helperScript: Qt.resolvedUrl("../scripts/clip-helper.py").toString().replace(/^file:\/\//, "")
    readonly property string launchScript: Qt.resolvedUrl("../scripts/launch-app.sh").toString().replace(/^file:\/\//, "")

    // Pure clipboard utility facades so standalone UI plugins never need
    // relative imports (`../../../utils/clipUtils.js`) outside their folder.
    function decodeJwt(text) { return ClipUtils.decodeJwt(text) }
    function parseEpoch(text) { return ClipUtils.parseEpoch(text) }
    function parseQueryParams(text) { return ClipUtils.parseQueryParams(text) }
    function buildUrlWithoutParams(url, skipMap) { return ClipUtils.buildUrlWithoutParams(url, skipMap) }
    function wcagBadges(colorInfo) { return ClipUtils.wcagBadges(colorInfo) }
    function colorShades(colorInfo) { return ClipUtils.colorShades(colorInfo) }
    function statsFor(text) { return ClipUtils.statsFor(text) }
    function computeLineDiff(aText, bText) { return ClipUtils.computeLineDiff(aText, bText) }
    function relativeTime(ts, nowMs) { return ClipUtils.relativeTime(ts, nowMs) }
    function tokenEstimate(text) { return ClipUtils.tokenEstimate(text) }
    function formatBytes(bytes) { return ClipUtils.formatBytes(bytes) }
    property bool _usePyHelperFallback: false
    property bool _usePyLinkFallback: false
    readonly property int maxEntries: Config.clipboardMaxEntries
    readonly property int maxTextChars: 256 * 1024
    property bool vaultBusy: false
    property bool ocrBusy: false
    property var _vaultJob: null
    property var _ocrCb: null
    property var _qrCb: null
    property string _lastQrText: ""
    property var _lastOcrJob: null
    property string _lastPruneJson: ""
    property bool _persistDirty: false

    Timer {
        id: persistTimer
        interval: 280
        onTriggered: root._flushPersist()
    }

    Component.onDestruction: {
        if (root._persistDirty) root._flushPersist()
    }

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
        onExited: (code) => {
            vaultProc.pendingInput = ""
            vaultProc.stdinEnabled = false
            if (code === 127) {
                const job = root._vaultJob
                root._vaultJob = null
                root.vaultBusy = false
                Notifs.notifySystem("VAULT", "BINARY MISSING", "Run ./scripts/build-native.sh to build dotz-vault.", 2)
                if (job) job.done({ ok: false, error: "vault_missing" })
            }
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
    function consumeEntropyHex(nBytes) {
        const want = Math.max(1, Math.min(256, Math.round(Number(nBytes) || 16))) * 2
        const out = root._entropyPool.length >= want ? root._entropyPool.slice(0, want) : root._entropyPool
        if (out.length > 0) root._entropyPool = root._entropyPool.slice(out.length)
        if (root._entropyPool.length < 128 && !rngProc.running) rngProc.running = true
        return out
    }

    function randomSalt() {
        const chunk = root.consumeEntropyHex(16)
        return Crypto.randomSalt(chunk.length >= 32 ? chunk : "")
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
    // Redirect stdout/stderr to /dev/null so wl-copy's forked daemon never holds pipes open
    // and onExited fires reliably the moment the Wayland selection is published.
    property bool _armingPaste: false
    Process {
        id: copyProc
        property string pendingText: ""
        property string queuedText: ""
        stdinEnabled: false
        command: ["sh", "-c", "wl-copy >/dev/null 2>&1"]
        onStarted: {
            if (copyProc.pendingText.length > 0) {
                copyProc.write(copyProc.pendingText)
                copyProc.pendingText = ""
            }
            copyProc.stdinEnabled = false
        }
        onExited: (exitCode) => {
            copyProc.stdinEnabled = false
            if (copyProc.queuedText.length > 0) {
                const next = copyProc.queuedText
                copyProc.queuedText = ""
                copyProc.pendingText = next
                copyProc.stdinEnabled = true
                copyProc.running = true
            } else {
                copyProc.pendingText = ""
                if (root._pendingDirectPaste === "paste") {
                    if (exitCode === 0) directPasteTimer.restart()
                    else root._pendingDirectPaste = ""
                }
            }
        }
    }

    // Safe binary image copy (redirects file directly to wl-copy via positional argv $1)
    Process {
        id: copyImgProc
        onExited: (exitCode) => {
            if (root._pendingDirectPaste === "pasteImg") {
                if (exitCode === 0) directPasteTimer.restart()
                else root._pendingDirectPaste = ""
            }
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
            Quickshell.execDetached(["mkdir", "-p", root.storeDir, root.blobDir])
        }
    }

    // Text clipboard watcher (keeps __DOTZ_CLIP__ token for start-dotz.sh & dotz-diag.sh)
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

    // Image clipboard watcher (also carries __DOTZ_CLIP__ so orphan cleanup & diag include it)
    Process {
        id: imageWatcher
        running: Config.clipboardSaveImages
        command: ["wl-paste", "--type", "image", "--watch", "sh", "-c", "printf '__DOTZ_CLIP__IMG__\\n'"]
        stdout: SplitParser {
            onRead: (line) => {
                if (line.indexOf("__DOTZ_CLIP__IMG__") >= 0 && !imgReadProc.running) {
                    imgReadTimer.restart()
                }
            }
        }
    }

    // Slight debounce lets multi-target clipboard offers settle (e.g. screenshot tools / browsers)
    Timer {
        id: imgReadTimer
        interval: 90
        onTriggered: {
            if (Config.clipboardSaveImages && !imgReadProc.running) {
                imgReadProc.running = true
            }
        }
    }

    // Respect x-kde-passwordManagerHint so Bitwarden/KeePassXC/1Password secrets never persist!
    // Also detects empty selections (__DOTZ_CLIP_EMPTY__) when a source app closes after copying
    // and silently re-claims ownership so Ctrl+V keeps working on Wayland without extra daemons.
    property bool _lastSeenWasSecret: false
    property double _lastReclaimMs: 0

    Timer {
        id: reclaimTimer
        interval: 120
        onTriggered: {
            if (root._lastSeenWasSecret || root._lastSecretCopied.length > 0) return
            if (Date.now() - root._lastReclaimMs < 600) return
            if (copyProc.running || copyImgProc.running) return
            if (root.lastText.length > 0) {
                if (ClipUtils.isSensitiveText(root.lastText) && Config.clipboardSecretPolicy !== "warn") return
                root._lastReclaimMs = Date.now()
                copyProc.queuedText = ""
                copyProc.pendingText = root.lastText
                copyProc.stdinEnabled = true
                copyProc.running = true
            } else if (root._lastImageHash.length > 0 && clipModel.count > 0) {
                const top = clipModel.get(0)
                if (top && top.isImage && top.imagePath) {
                    root._lastReclaimMs = Date.now()
                    copyImgProc.command = ["sh", "-c", "wl-copy --type image/png < \"$1\" >/dev/null 2>&1", "sh", String(top.imagePath)]
                    copyImgProc.running = true
                }
            }
        }
    }

    Process {
        id: readProc
        command: [
            "sh", "-c",
            "types=$(wl-paste --list-types 2>/dev/null) || { printf '__DOTZ_CLIP_EMPTY__\\n'; exit 0; }; " +
            "[ -n \"$types\" ] || { printf '__DOTZ_CLIP_EMPTY__\\n'; exit 0; }; " +
            "if printf '%s\\n' \"$types\" | grep -qi 'x-kde-passwordManagerHint'; then " +
            "  hint=$(wl-paste --no-newline --type x-kde-passwordManagerHint 2>/dev/null || true); " +
            "  if [ \"$hint\" = \"secret\" ]; then printf '__DOTZ_CLIP_SECRET__\\n'; exit 0; fi; " +
            "fi; " +
            "wl-paste --no-newline --type text 2>/dev/null || true"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const txt = text || ""
                if (txt === "__DOTZ_CLIP_SECRET__\n" || txt === "__DOTZ_CLIP_SECRET__") {
                    reclaimTimer.stop()
                    root._lastSeenWasSecret = true
                    return
                }
                if (txt === "__DOTZ_CLIP_EMPTY__\n" || txt === "__DOTZ_CLIP_EMPTY__") {
                    if (!root._lastSeenWasSecret && root._lastSecretCopied.length === 0) {
                        reclaimTimer.restart()
                    }
                    return
                }
                if (txt.trim().length > 0) {
                    reclaimTimer.stop()
                    root._lastSeenWasSecret = false
                    root.record(txt)
                }
            }
        }
    }

    FileView {
        id: snippetsFile
        path: root.snippetsPath
        blockLoading: true
        printErrors: false
        onLoaded: root._loadSnippets()
        onLoadFailed: {
            root.snippetsLoaded = true
            root.snippets = [
                { id: 1, trigger: "date", title: "Today's Date", body: "{{date}}" },
                { id: 2, trigger: "dt", title: "Date & Time", body: "{{datetime}}" },
                { id: 3, trigger: "uuid", title: "Fresh UUID v4", body: "{{uuid}}" },
                { id: 4, trigger: "mdlink", title: "Markdown Link", body: "[Link]({{clipboard}})" }
            ]
        }
    }

    function _loadSnippets() {
        if (root.snippetsLoaded) return
        root.snippetsLoaded = true
        const raw = snippetsFile.text()
        if (!raw || !raw.trim()) return
        try {
            const arr = JSON.parse(raw)
            if (Array.isArray(arr)) root.snippets = arr
        } catch (e) {}
    }

    function _saveSnippets() {
        try {
            snippetsFile.setText(JSON.stringify(root.snippets, null, 2))
        } catch (e) {}
    }

    function addSnippet(trigger, title, body) {
        const trig = String(trigger || "").trim().toLowerCase()
        const b = String(body || "")
        if (!trig || !b) return false
        const next = root.snippets.slice()
        let maxId = 0
        for (let i = 0; i < next.length; i++) maxId = Math.max(maxId, Number(next[i].id) || 0)
        next.push({ id: maxId + 1, trigger: trig, title: String(title || trig), body: b })
        root.snippets = next
        root._saveSnippets()
        return true
    }

    function removeSnippet(id) {
        root.snippets = root.snippets.filter(s => Number(s.id) !== Number(id))
        root._saveSnippets()
    }

    function expandSnippet(body) {
        return Snippets.expand(body, {
            clipboard: root.lastText || "",
            entropyHex: root._entropyPool || ""
        })
    }

    Timer {
        id: ephemeralTimer
        interval: 5000
        repeat: true
        running: root._ephemeralCounter > 0
        onTriggered: {
            const now = Date.now()
            let left = 0
            for (const k in root._ephemeralIds) {
                if (now >= root._ephemeralIds[k]) {
                    const id = parseInt(k, 10)
                    delete root._ephemeralIds[k]
                    root.removeEntry(id)
                } else left++
            }
            root._ephemeralCounter = left
        }
    }

    Timer {
        id: directPasteTimer
        interval: 180
        onTriggered: {
            const mode = root._pendingDirectPaste
            root._pendingDirectPaste = ""
            if (!mode) return
            Quickshell.execDetached([
                "sh", "-c",
                "command -v wtype >/dev/null 2>&1 && wtype -M ctrl v -m ctrl || true"
            ])
        }
    }

    // Capture raw image bytes straight from wl-paste -> native C11 dotz-clip (fallback: clip-helper.py)
    Process {
        id: imgReadProc
        command: [
            "sh", "-c",
            "types=$(wl-paste --list-types 2>/dev/null) || exit 0; " +
            "mime=''; " +
            "for m in image/png image/webp image/jpeg image/gif image/bmp image/tiff image/svg+xml; do " +
            "  printf '%s\\n' \"$types\" | grep -qxF \"$m\" && { mime=\"$m\"; break; }; " +
            "done; " +
            "[ -n \"$mime\" ] || exit 0; " +
            "if [ -x \"$1\" ] && [ \"$mime\" != \"image/gif\" ] && [ \"$mime\" != \"image/bmp\" ] && [ \"$mime\" != \"image/tiff\" ]; then " +
            "  wl-paste --no-newline --type \"$mime\" 2>/dev/null | \"$1\" save-image \"$mime\"; " +
            "else " +
            "  wl-paste --no-newline --type \"$mime\" 2>/dev/null | python3 \"$2\" save-image \"$mime\"; " +
            "fi",
            "sh",
            root.clipBin,
            root.helperScript
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const info = JSON.parse(raw)
                    if (info && info.ok && info.imagePath) {
                        root.recordImage(info)
                    }
                } catch (e) {}
            }
        }
    }

    // Local OCR queue (offline tesseract)
    property var ocrQueue: []
    Process {
        id: ocrProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                const id = root.pendingOcrId
                const cb = root._ocrCb
                root.pendingOcrId = -1
                root._ocrCb = null
                root.ocrBusy = false
                let res = null
                try { res = JSON.parse(raw) } catch (e) { res = null }
                if (res && res.ok && id >= 0) {
                    const idx = root.indexOfId(id)
                    if (idx >= 0) {
                        clipModel.setProperty(idx, "ocrText", String(res.text || ""))
                        root.persist()
                        root.metaVersion++
                    }
                }
                if (cb) cb(res || { ok: false, error: "ocr_failed" })
                if (root.ocrQueue.length > 0) ocrPumpTimer.restart()
            }
        }
        onExited: (code) => {
            if (code === 127 && !root._usePyHelperFallback) {
                root._usePyHelperFallback = true
                if (root._lastOcrJob) {
                    const retryJob = root._lastOcrJob
                    root._lastOcrJob = null
                    root.ocrBusy = false
                    root.pendingOcrId = -1
                    root._ocrCb = null
                    root.ocrQueue.unshift(retryJob)
                    ocrPumpTimer.restart()
                    return
                }
            }
            root._lastOcrJob = null
            if (root.ocrBusy) {
                root.ocrBusy = false
                root.pendingOcrId = -1
                const cb = root._ocrCb
                root._ocrCb = null
                if (cb) cb({ ok: false, error: "ocr_exit" })
            }
            if (!ocrProc.running && root.ocrQueue.length > 0) ocrPumpTimer.restart()
        }
    }

    Timer {
        id: ocrPumpTimer
        interval: 220
        onTriggered: root.pumpOcrQueue()
    }

    // QR code generator (text piped via stdin so secrets never appear in argv!)
    Process {
        id: qrProc
        property string pendingInput: ""
        stdinEnabled: false
        onStarted: {
            if (qrProc.pendingInput.length > 0) {
                qrProc.write(qrProc.pendingInput)
                qrProc.pendingInput = ""
            }
            qrProc.stdinEnabled = false
        }
        onExited: (code) => {
            qrProc.pendingInput = ""
            qrProc.stdinEnabled = false
            if (code === 127 && !root._usePyHelperFallback) {
                root._usePyHelperFallback = true
                if (root._lastQrText.length > 0) {
                    const s = root._lastQrText
                    const cb = root._qrCb
                    root._lastQrText = ""
                    root._qrCb = null
                    Qt.callLater(() => root.generateQr(s, cb))
                    return
                }
            }
            root._lastQrText = ""
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const cb = root._qrCb
                root._qrCb = null
                let res = null
                try { res = JSON.parse((this.text || "").trim()) } catch (e) { res = null }
                if (cb) cb(res || { ok: false, error: "qr_failed" })
            }
        }
    }

    // Image cache/storage pruning (removes orphaned files when entries are deleted/evicted)
    Process {
        id: pruneProc
        property string pendingInput: ""
        stdinEnabled: false
        onStarted: {
            if (pruneProc.pendingInput.length > 0) {
                pruneProc.write(pruneProc.pendingInput)
                pruneProc.pendingInput = ""
            }
            pruneProc.stdinEnabled = false
        }
        onExited: (code) => {
            pruneProc.pendingInput = ""
            pruneProc.stdinEnabled = false
            if (code === 127 && !root._usePyHelperFallback) {
                root._usePyHelperFallback = true
                if (root._lastPruneJson.length > 0) {
                    pruneTimer.restart()
                    return
                }
            }
            root._lastPruneJson = ""
        }
    }
    Timer {
        id: pruneTimer
        interval: 1500
        onTriggered: root._runPrune()
    }

    // Rich link favicon + metadata (title + og:image card) fetcher
    property var previewQueue: []
    Process {
        id: previewProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                const id = root.pendingPreviewId
                root.pendingPreviewId = -1
                let info = null
                try { info = JSON.parse(raw) } catch (e) { info = null }
                if (info && id >= 0) {
                    const idx = root.indexOfId(id)
                    if (idx >= 0) {
                        const cur = clipModel.get(idx)
                        const iconP = String(info.icon || "")
                        const ogP = String(info.preview || "")
                        const titleS = String(info.title || "")
                        const siteS = String(info.site || "")
                        const darkIc = !!info.darkIcon
                        const nextIcon = iconP.length > 0 ? iconP : cur.previewPath
                        const nextOg = ogP.length > 0 ? ogP : cur.linkPreviewPath
                        const nextTitle = titleS.length > 0 ? titleS : cur.linkTitle
                        const nextSite = siteS.length > 0 ? siteS : cur.linkSite
                        const changed = (nextIcon !== cur.previewPath)
                            || (nextOg !== cur.linkPreviewPath)
                            || (nextTitle !== cur.linkTitle)
                            || (nextSite !== cur.linkSite)
                            || (darkIc !== cur.darkIcon)
                        if (changed) {
                            clipModel.set(idx, {
                                previewPath: nextIcon,
                                linkPreviewPath: nextOg,
                                linkTitle: nextTitle,
                                linkSite: nextSite,
                                darkIcon: darkIc
                            })
                            root.persist()
                            root.metaVersion++
                        } else if (!info.ok) {
                            root.failedPreviewIds[id] = true
                        }
                    }
                } else if (id >= 0) {
                    root.failedPreviewIds[id] = true
                }
                root.pumpPreviewQueue()
            }
        }
        onExited: (code) => {
            if (code === 127 && !root._usePyLinkFallback) {
                root._usePyLinkFallback = true
                if (root.pendingPreviewId >= 0) {
                    const retryIdx = root.indexOfId(root.pendingPreviewId)
                    if (retryIdx >= 0) {
                        root.previewQueue.unshift({ id: root.pendingPreviewId, url: String(clipModel.get(retryIdx).text || "").trim() })
                    }
                    root.pendingPreviewId = -1
                }
                previewPumpTimer.restart()
                return
            }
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
        interval: 120
        onTriggered: root.pumpPreviewQueue()
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.storeDir, root.blobDir])
        if (!rngProc.running) rngProc.running = true
        if (!root.loaded) root.loadFromDisk()
        if (!readProc.running) readProc.running = true
        if (Config.clipboardSaveImages && !imgReadProc.running) imgReadTimer.restart()
    }

    function isUrl(s) {
        return ClipUtils.isUrl(s)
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

    function _needsIconUpgrade(prev) {
        const p = String(prev || "")
        return p.length === 0 || p.indexOf("-icon-v4.png") < 0
    }

    function _makeEntry(obj) {
        return {
            id: Number(obj.id) || 1,
            text: String(obj.text || ""),
            cipherHex: String(obj.cipherHex || ""),
            cipherNonce: String(obj.cipherNonce || ""),
            cipherMac: String(obj.cipherMac || ""),
            kdfRounds: Number(obj.kdfRounds) || 0,
            vaultVersion: Number(obj.vaultVersion) || 0,
            vaultOps: Number(obj.vaultOps) || 0,
            vaultMem: Number(obj.vaultMem) || 0,
            legacyText: String(obj.legacyText || ""),
            stamp: String(obj.stamp || ""),
            timestamp: Number(obj.timestamp) || 0,
            copyCount: Number(obj.copyCount) || 1,
            isUrl: !!obj.isUrl,
            isImage: !!obj.isImage,
            clipType: String(obj.clipType || (obj.isImage ? "image" : (obj.isUrl ? "url" : "text"))),
            codeLang: String(obj.codeLang || ""),
            sensitive: !!obj.sensitive,
            domain: String(obj.domain || ""),
            previewPath: String(obj.previewPath || ""),
            linkPreviewPath: String(obj.linkPreviewPath || ""),
            linkTitle: String(obj.linkTitle || ""),
            linkSite: String(obj.linkSite || ""),
            darkIcon: !!obj.darkIcon,
            imgHash: String(obj.imgHash || ""),
            imagePath: String(obj.imagePath || ""),
            thumbPath: String(obj.thumbPath || ""),
            imgWidth: Number(obj.imgWidth) || 0,
            imgHeight: Number(obj.imgHeight) || 0,
            imgBytes: Number(obj.imgBytes) || 0,
            imgFormat: String(obj.imgFormat || ""),
            dominantColor: String(obj.dominantColor || ""),
            ocrText: String(obj.ocrText || ""),
            favorite: !!obj.favorite,
            locked: !!obj.locked,
            lockSalt: String(obj.lockSalt || ""),
            lockHash: String(obj.lockHash || ""),
            tagsCsv: String(obj.tagsCsv || ""),
            blobPath: String(obj.blobPath || ""),
            fullLen: Number(obj.fullLen) || 0,
            expireAtMs: Number(obj.expireAtMs) || 0
        }
    }

    readonly property string blobDir: storeDir + "/clipboard-blobs"
    FileView {
        id: blobIO
        blockLoading: true
        printErrors: false
    }

    function _deleteBlob(bp) {
        const p = String(bp || "")
        if (p.length > 0) Quickshell.execDetached(["rm", "-f", p])
    }

    function _stripFromUiState(id) {
        const nid = Number(id)
        let changed = false
        if (root.stackIds.indexOf(nid) >= 0) {
            root.stackIds = root.stackIds.filter(x => Number(x) !== nid)
            changed = true
        }
        if (root.diffMarkId === nid) {
            root.diffMarkId = -1
            changed = true
        }
        if (changed) root.metaVersion++
    }

    function fullTextFor(id) {
        const idx = root.indexOfId(id)
        if (idx < 0) return ""
        const r = clipModel.get(idx)
        if (r.locked) return root.unlockedTexts[String(id)] || ""
        const bp = String(r.blobPath || "")
        if (bp.length > 0) {
            blobIO.path = bp
            blobIO.reload()
            const full = String(blobIO.text() || "")
            if (full.length > 0) return full
        }
        return String(r.text || "")
    }

    function _writeBlob(id, fullText) {
        const p = root.blobDir + "/" + String(id) + ".txt"
        blobIO.path = p
        blobIO.setText(String(fullText || ""))
        return p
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
            const nowMs = Date.now()
            let maxId = 0
            let expiredCount = 0
            for (let i = 0; i < items.length; i++) {
                const it = items[i]
                const id = Number(it.id) || (i + 1)
                if (id > maxId) maxId = id
                const expMs = Number(it.expireAtMs) || 0
                if (expMs > 0 && nowMs >= expMs) {
                    if (it.blobPath) root._deleteBlob(String(it.blobPath))
                    expiredCount++
                    continue
                }
                const txt = String(it.text || "")
                const imgFlag = !!it.isImage && String(it.imagePath || "").length > 0
                const urlFlag = !imgFlag && (!!it.isUrl || root.isUrl(txt))
                const prev = String(it.previewPath || "")
                const vVer = Number(it.vaultVersion) || 0
                const locked = !!it.locked && (vVer >= 2 ? String(it.cipherHex || "").length > 0 : String(it.lockHash || "").length > 0)
                const cType = imgFlag ? "image" : (locked ? "text" : String(it.clipType || ClipUtils.detectType(txt)))
                const cLang = (!imgFlag && !locked && (cType === "code" || cType === "json")) ? String(it.codeLang || ClipUtils.codeLanguage(txt)) : ""
                const sens = (!imgFlag && !locked) ? (!!it.sensitive || ClipUtils.isSensitiveText(txt)) : false
                clipModel.append(root._makeEntry({
                    id: id,
                    text: locked ? "" : txt,
                    cipherHex: it.cipherHex,
                    cipherNonce: it.cipherNonce,
                    cipherMac: it.cipherMac,
                    kdfRounds: it.kdfRounds,
                    vaultVersion: vVer,
                    vaultOps: it.vaultOps,
                    vaultMem: it.vaultMem,
                    legacyText: (locked && !it.cipherHex && txt.length > 0) ? txt : "",
                    stamp: it.stamp,
                    timestamp: it.timestamp || 0,
                    copyCount: it.copyCount || 1,
                    isUrl: urlFlag,
                    isImage: imgFlag,
                    clipType: cType,
                    codeLang: cLang,
                    sensitive: sens,
                    domain: it.domain || (urlFlag ? root.extractDomain(txt) : ""),
                    previewPath: prev,
                    linkPreviewPath: it.linkPreviewPath || "",
                    linkTitle: it.linkTitle || "",
                    linkSite: it.linkSite || "",
                    darkIcon: !!it.darkIcon,
                    imgHash: it.imgHash || "",
                    imagePath: it.imagePath || "",
                    thumbPath: it.thumbPath || "",
                    imgWidth: it.imgWidth || 0,
                    imgHeight: it.imgHeight || 0,
                    imgBytes: it.imgBytes || 0,
                    imgFormat: it.imgFormat || "",
                    dominantColor: it.dominantColor || "",
                    ocrText: it.ocrText || "",
                    favorite: !!it.favorite,
                    tagsCsv: Array.isArray(it.tags) ? it.tags.join(",") : String(it.tagsCsv || ""),
                    blobPath: String(it.blobPath || ""),
                    fullLen: Number(it.fullLen) || 0,
                    expireAtMs: expMs,
                    locked: locked,
                    lockSalt: it.lockSalt,
                    lockHash: it.lockHash
                }))
                if (expMs > 0) {
                    root._ephemeralIds[String(id)] = expMs
                    root._ephemeralCounter++
                }
                if (!imgFlag && !locked && !it.blobPath && txt.length > 8192) {
                    root._persistDirty = true
                }
                if (Config.clipboardLinkPreviews && urlFlag && !locked && root._needsIconUpgrade(prev) && root.previewQueue.length < 60) {
                    root.previewQueue.push({ id: id, url: txt.trim() })
                }
            }
            root.nextId = Math.max(Number(data.nextId) || 1, maxId + 1)
            if (clipModel.count > 0) {
                const top = clipModel.get(0)
                if (!top.isImage && !top.locked) root.lastText = root.fullTextFor(top.id)
            }
            root.pumpPreviewQueue()
            pruneTimer.restart()
            if (expiredCount > 0) root._persistDirty = true
            if (root._persistDirty) persistTimer.restart()
        } catch (e) {
            console.warn("dotz: could not parse clipboard.json:", e)
        }
    }

    function persist() {
        root._persistDirty = true
        persistTimer.restart()
    }

    function _flushPersist() {
        root._persistDirty = false
        persistTimer.stop()
        const items = []
        let needBlobDir = false
        for (let i = 0; i < clipModel.count; i++) {
            const r = clipModel.get(i)
            const locked = !!r.locked
            let saveTxt = locked ? (r.cipherHex ? "" : String(r.legacyText || "")) : String(r.text || "")
            let bPath = String(r.blobPath || "")
            let fLen = Number(r.fullLen) || 0
            if (!locked && !r.isImage && saveTxt.length > 8192) {
                if (!needBlobDir) {
                    Quickshell.execDetached(["mkdir", "-p", root.blobDir])
                    needBlobDir = true
                }
                fLen = saveTxt.length
                bPath = root._writeBlob(r.id, saveTxt)
                saveTxt = saveTxt.slice(0, 4096)
                clipModel.setProperty(i, "blobPath", bPath)
                clipModel.setProperty(i, "fullLen", fLen)
                clipModel.setProperty(i, "text", saveTxt)
            }
            items.push({
                id: r.id,
                text: saveTxt,
                blobPath: bPath,
                fullLen: fLen,
                expireAtMs: Number(r.expireAtMs) || 0,
                cipherHex: locked ? String(r.cipherHex || "") : "",
                cipherNonce: locked ? String(r.cipherNonce || "") : "",
                cipherMac: locked ? String(r.cipherMac || "") : "",
                kdfRounds: locked ? (Number(r.kdfRounds) || 0) : 0,
                vaultVersion: locked ? (Number(r.vaultVersion) || 0) : 0,
                vaultOps: locked ? (Number(r.vaultOps) || 0) : 0,
                vaultMem: locked ? (Number(r.vaultMem) || 0) : 0,
                stamp: r.stamp,
                timestamp: Number(r.timestamp) || 0,
                copyCount: Number(r.copyCount) || 1,
                isUrl: !!r.isUrl,
                isImage: !!r.isImage,
                clipType: String(r.clipType || "text"),
                codeLang: String(r.codeLang || ""),
                sensitive: !!r.sensitive,
                domain: r.domain,
                previewPath: r.previewPath,
                linkPreviewPath: String(r.linkPreviewPath || ""),
                linkTitle: String(r.linkTitle || ""),
                linkSite: String(r.linkSite || ""),
                darkIcon: !!r.darkIcon,
                imgHash: String(r.imgHash || ""),
                imagePath: String(r.imagePath || ""),
                thumbPath: String(r.thumbPath || ""),
                imgWidth: Number(r.imgWidth) || 0,
                imgHeight: Number(r.imgHeight) || 0,
                imgBytes: Number(r.imgBytes) || 0,
                imgFormat: String(r.imgFormat || ""),
                dominantColor: String(r.dominantColor || ""),
                ocrText: String(r.ocrText || ""),
                favorite: !!r.favorite,
                locked: locked,
                lockSalt: String(r.lockSalt || ""),
                lockHash: String(r.lockHash || ""),
                tags: String(r.tagsCsv || "").split(",").map(t => t.trim()).filter(t => t.length > 0)
            })
        }
        try {
            storeFile.setText(JSON.stringify({ version: 2, nextId: root.nextId, items: items }))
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
        const oldBlob = String(clipModel.get(idx).blobPath || "")
        clipModel.setProperty(idx, "text", "")
        clipModel.setProperty(idx, "blobPath", "")
        clipModel.setProperty(idx, "fullLen", 0)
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
        root._deleteBlob(oldBlob)
        root.persist()
    }

    function lockWithPasswordAsync(id, password, cb) {
        const idx = indexOfId(id)
        const pw = String(password || "")
        if (idx < 0 || pw.length === 0) { if (cb) cb(false, "ENTER A PASSWORD"); return }
        const r = clipModel.get(idx)
        if (r.isImage) { if (cb) cb(false, "TEXT ONLY"); return }
        const oldBlob = String(r.blobPath || "")
        const plain = r.locked ? (root.unlockedTexts[String(id)] || String(r.legacyText || "")) : root.fullTextFor(id)
        root._runVault("encrypt", { password: pw, plaintext: plain }, function(res) {
            if (!res || !res.ok) {
                if (cb) cb(false, "VAULT ERROR")
                return
            }
            const curIdx = indexOfId(id)
            if (curIdx < 0) { if (cb) cb(false, "ITEM REMOVED"); return }
            root._applyV2Cipher(curIdx, res)
            root._deleteBlob(oldBlob)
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
        const ok = root.unlockForSession(id, password)
        if (!ok) { if (cb) cb(false, "WRONG PASSWORD!"); return }
        const plain = root.unlockedTexts[String(id)] || ""
        root._upgradeToV2InPlace(id, String(password || ""), plain)
        if (cb) cb(true, "")
    }

    function _clearLockFields(idx, plain) {
        const oldBlob = String(clipModel.get(idx).blobPath || "")
        clipModel.setProperty(idx, "text", plain)
        clipModel.setProperty(idx, "blobPath", "")
        clipModel.setProperty(idx, "fullLen", 0)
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
        root._deleteBlob(oldBlob)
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
        if (r.isImage) return false
        const oldBlob = String(r.blobPath || "")
        const plain = r.locked ? (root.unlockedTexts[String(id)] || String(r.legacyText || "")) : root.fullTextFor(id)
        const salt = root.randomSalt()
        const nonce = root.randomSalt()
        if (!salt || !nonce) {
            Notifs.notifySystem("VAULT", "SEEDING ENTROPY", "Please try locking again in a moment.", 1)
            return false
        }
        const keyHex = root.stretchKey(pw, salt)
        const enc = Crypto.encryptText(plain, keyHex, nonce)
        const verifier = root.sha256("verify:" + keyHex)
        clipModel.setProperty(idx, "text", "")
        clipModel.setProperty(idx, "blobPath", "")
        clipModel.setProperty(idx, "fullLen", 0)
        clipModel.setProperty(idx, "legacyText", "")
        clipModel.setProperty(idx, "cipherHex", enc.cipherHex)
        clipModel.setProperty(idx, "cipherNonce", nonce)
        clipModel.setProperty(idx, "cipherMac", enc.macHex)
        clipModel.setProperty(idx, "kdfRounds", 2000)
        clipModel.setProperty(idx, "favorite", true)
        clipModel.setProperty(idx, "locked", true)
        clipModel.setProperty(idx, "lockSalt", salt)
        clipModel.setProperty(idx, "lockHash", verifier)
        root._deleteBlob(oldBlob)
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
        const oldBlob = String(r.blobPath || "")
        clipModel.setProperty(idx, "text", plain)
        clipModel.setProperty(idx, "blobPath", "")
        clipModel.setProperty(idx, "fullLen", 0)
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
        root._deleteBlob(oldBlob)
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
        if (r.locked && r.favorite) return
        clipModel.setProperty(idx, "favorite", !r.favorite)
        root.persist()
    }

    function pumpPreviewQueue() {
        if (!Config.clipboardLinkPreviews || previewProc.running || root.previewQueue.length === 0) return
        const job = root.previewQueue.shift()
        if (!job) return
        root.pendingPreviewId = job.id
        previewProc.command = root._usePyLinkFallback
            ? ["python3", root.previewScript, "--json", job.url]
            : [root.linkBin, "--json", job.url]
        previewProc.running = true
    }

    function markPreviewMissing(id, field) {
        const idx = root.indexOfId(id)
        if (idx < 0) return
        const r = clipModel.get(idx)
        if (!r || !r.isUrl || r.isImage || r.locked) return
        const key = (field === "linkPreviewPath") ? "linkPreviewPath" : "previewPath"
        if (String(r[key] || "").length === 0) return
        clipModel.setProperty(idx, key, "")
        delete root.failedPreviewIds[id]
        root.metaVersion++
        if (Config.clipboardLinkPreviews) {
            for (let q = 0; q < root.previewQueue.length; q++) {
                if (root.previewQueue[q].id === id) return
            }
            root.previewQueue.push({ id: id, url: root.fullTextFor(id).trim() })
            root.pumpPreviewQueue()
        }
    }

    function refreshMissingPreviews() {
        if (!Config.clipboardLinkPreviews) return
        const queued = ({})
        for (let q = 0; q < root.previewQueue.length; q++) queued[root.previewQueue[q].id] = true
        for (let i = 0; i < clipModel.count && root.previewQueue.length < 60; i++) {
            const r = clipModel.get(i)
            const prev = String(r.previewPath || "")
            if (r.isUrl && !r.isImage && !r.locked && !queued[r.id] && !root.failedPreviewIds[r.id] && root._needsIconUpgrade(prev)) {
                root.previewQueue.push({ id: r.id, url: String(r.text || "").trim() })
            }
        }
        root.pumpPreviewQueue()
    }

    function _helperCmd(subArgs) {
        return root._usePyHelperFallback
            ? ["python3", root.helperScript].concat(subArgs)
            : [root.clipBin].concat(subArgs)
    }

    function pumpOcrQueue() {
        if (ocrProc.running || root.ocrQueue.length === 0) return
        const job = root.ocrQueue.shift()
        if (!job) return
        root.ocrBusy = true
        root.pendingOcrId = job.id
        root._ocrCb = job.cb || null
        root._lastOcrJob = job
        ocrProc.command = root._helperCmd(["ocr", job.path])
        ocrProc.running = true
    }

    function runOcr(id, cb) {
        const idx = indexOfId(id)
        if (idx < 0) { if (cb) cb({ ok: false, error: "not_found" }); return }
        const r = clipModel.get(idx)
        if (!r.isImage || !r.imagePath) { if (cb) cb({ ok: false, error: "not_image" }); return }
        if (r.ocrText && String(r.ocrText).trim().length > 0) {
            if (cb) cb({ ok: true, text: String(r.ocrText) })
            return
        }
        root.ocrQueue.unshift({ id: id, path: String(r.imagePath), cb: cb })
        root.pumpOcrQueue()
    }

    function generateQr(text, cb) {
        const s = String(text || "").trim()
        if (!s || qrProc.running) { if (cb) cb({ ok: false, error: "busy_or_empty" }); return }
        const outPath = root.cacheDir + "/clipboard-thumbs/qr-" + root.sha256(s).slice(0, 16) + ".png"
        root._qrCb = cb || null
        root._lastQrText = s
        qrProc.pendingInput = s
        qrProc.stdinEnabled = true
        qrProc.command = root._helperCmd(["qr", outPath])
        qrProc.running = true
    }

    function _runPrune() {
        if (pruneProc.running) { pruneTimer.restart(); return }
        const keep = []
        for (let i = 0; i < clipModel.count; i++) {
            const r = clipModel.get(i)
            if (r.imagePath) keep.push(String(r.imagePath))
            if (r.thumbPath) keep.push(String(r.thumbPath))
        }
        const payload = JSON.stringify(keep)
        root._lastPruneJson = payload
        pruneProc.pendingInput = payload
        pruneProc.stdinEnabled = true
        pruneProc.command = root._helperCmd(["prune"])
        pruneProc.running = true
    }

    function _evictOverflow() {
        const evictedBlobs = []
        const evictedIds = []
        if (clipModel.count > root.maxEntries) {
            for (let j = clipModel.count - 1; j >= 0 && clipModel.count > root.maxEntries; j--) {
                const rr = clipModel.get(j)
                if (!rr.favorite && !rr.locked) {
                    if (rr.blobPath) evictedBlobs.push(String(rr.blobPath))
                    evictedIds.push(rr.id)
                    clipModel.remove(j)
                }
            }
        }
        // Keep image disk usage bounded (never evict favorited images)
        let imgCount = 0
        for (let i = 0; i < clipModel.count; i++) {
            if (clipModel.get(i).isImage && !clipModel.get(i).favorite) imgCount++
        }
        const imgCap = Math.max(10, Config.clipboardMaxImages)
        if (imgCount > imgCap) {
            for (let j = clipModel.count - 1; j >= 0 && imgCount > imgCap; j--) {
                const rr = clipModel.get(j)
                if (rr.isImage && !rr.favorite) {
                    evictedIds.push(rr.id)
                    clipModel.remove(j)
                    imgCount--
                }
            }
            pruneTimer.restart()
        }
        for (let b = 0; b < evictedBlobs.length; b++) root._deleteBlob(evictedBlobs[b])
        for (let k = 0; k < evictedIds.length; k++) root._stripFromUiState(evictedIds[k])
    }

    function recordImage(info) {
        const hash = String(info.hash || "")
        if (!hash) return
        if (hash === root._lastImageHash) return
        root._lastImageHash = hash
        root.lastText = ""
        root._lastSeenWasSecret = false
        reclaimTimer.stop()

        let existingFav = false
        let existingOcr = ""
        let existingCount = 0
        for (let i = 0; i < clipModel.count; i++) {
            const cur = clipModel.get(i)
            if (cur.isImage && cur.imgHash === hash) {
                existingFav = !!cur.favorite
                existingOcr = String(cur.ocrText || "")
                existingCount = Number(cur.copyCount) || 1
                clipModel.remove(i)
                break
            }
        }

        const id = root.nextId++
        const now = new Date()
        clipModel.insert(0, root._makeEntry({
            id: id,
            stamp: root.formatStamp(now),
            timestamp: now.getTime(),
            copyCount: existingCount + 1,
            isImage: true,
            clipType: "image",
            imgHash: hash,
            imagePath: String(info.imagePath || ""),
            thumbPath: String(info.thumbPath || info.imagePath || ""),
            imgWidth: Number(info.width) || 0,
            imgHeight: Number(info.height) || 0,
            imgBytes: Number(info.bytes) || 0,
            imgFormat: String(info.format || "PNG"),
            dominantColor: String(info.dominantColor || ""),
            ocrText: existingOcr,
            favorite: existingFav
        }))

        root._evictOverflow()
        root.persist()

        if (Config.clipboardAutoOcr && existingOcr.length === 0 && info.imagePath && root.ocrQueue.length < 12) {
            root.ocrQueue.push({ id: id, path: String(info.imagePath), cb: null })
            ocrPumpTimer.restart()
        }
    }

    function record(rawText) {
        let txt = String(rawText || "")
        if (txt.trim().length === 0) return
        if (txt.length > root.maxTextChars) {
            txt = txt.slice(0, root.maxTextChars)
        }
        if (txt === root.lastText) return
        root.lastText = txt
        root._lastImageHash = ""

        let existingPreview = ""
        let existingOg = ""
        let existingTitle = ""
        let existingSite = ""
        let existingDark = false
        let existingFav = false
        let existingCount = 0
        for (let i = 0; i < clipModel.count; i++) {
            const cur = clipModel.get(i)
            if (cur.isImage || cur.locked) continue
            const matches = (Number(cur.fullLen) > 0)
                ? (Number(cur.fullLen) === txt.length && root.fullTextFor(cur.id) === txt)
                : (cur.text === txt)
            if (matches) {
                existingPreview = cur.previewPath
                existingOg = cur.linkPreviewPath
                existingTitle = cur.linkTitle
                existingSite = cur.linkSite
                existingDark = !!cur.darkIcon
                existingFav = !!cur.favorite
                existingCount = Number(cur.copyCount) || 1
                if (cur.blobPath) root._deleteBlob(cur.blobPath)
                root._stripFromUiState(cur.id)
                clipModel.remove(i)
                break
            }
        }

        const id = root.nextId++
        const now = new Date()
        const urlFlag = root.isUrl(txt)
        const dom = urlFlag ? root.extractDomain(txt) : ""
        const cType = ClipUtils.detectType(txt)
        const cLang = (cType === "code" || cType === "json") ? ClipUtils.codeLanguage(txt) : ""
        const sens = ClipUtils.isSensitiveText(txt)

        if (sens && Config.clipboardSecretPolicy === "ignore") {
            Notifs.notifySystem("SECRET SHIELD", "SKIPPED SECRET", "Sensitive text was not saved to history.", 1)
            return
        }

        clipModel.insert(0, root._makeEntry({
            id: id,
            text: txt,
            stamp: root.formatStamp(now),
            timestamp: now.getTime(),
            copyCount: existingCount + 1,
            isUrl: urlFlag,
            isImage: false,
            clipType: cType,
            codeLang: cLang,
            sensitive: sens,
            domain: dom,
            previewPath: existingPreview,
            linkPreviewPath: existingOg,
            linkTitle: existingTitle,
            linkSite: existingSite,
            darkIcon: existingDark,
            favorite: existingFav
        }))

        if (sens && Config.clipboardSecretPolicy === "ephemeral") {
            const expAt = Date.now() + 60000
            clipModel.setProperty(0, "expireAtMs", expAt)
            root._ephemeralIds[String(id)] = expAt
            root._ephemeralCounter++
            Notifs.notifySystem("SECRET SHIELD", "EPHEMERAL SECRET", "Auto-deletes from history in 60s.", 1)
        } else if (sens && Config.clipboardSecretPolicy === "auto_lock") {
            Notifs.notifySystem("SECRET SHIELD", "SECRET DETECTED", "Open Clipboard Studio to lock with Vault password.", 1)
        }

        root._evictOverflow()

        if (Config.clipboardLinkPreviews && urlFlag && root._needsIconUpgrade(existingPreview)) {
            root.previewQueue.push({ id: id, url: txt.trim() })
            root.pumpPreviewQueue()
        }
        root.persist()
    }

    // Copy generated password transiently without recording in clipboard.json!
    function copySecretTransient(txt, label) {
        const s = String(txt || "")
        if (!s) return
        root.lastText = s
        root._lastSecretCopied = s
        root._lastSeenWasSecret = true
        reclaimTimer.stop()
        if (copyProc.running) {
            copyProc.queuedText = s
        } else {
            copyProc.queuedText = ""
            copyProc.pendingText = s
            copyProc.stdinEnabled = true
            copyProc.running = true
        }
        secretClearTimer.restart()
        Notifs.notifySystem("SECRET", label || "GENERATED", "Copied transiently (not saved to history).", 1)
    }

    function pasteTextDirect(txt, label, isSecret) {
        directPasteTimer.stop()
        root._armingPaste = true
        root._pendingDirectPaste = "paste"
        root.copyText(txt, label, isSecret)
        root._armingPaste = false
    }

    // ---- Tags / Collections ----
    function tagsOf(id) {
        const idx = root.indexOfId(id)
        if (idx < 0) return []
        const raw = String(clipModel.get(idx).tagsCsv || "")
        return raw ? raw.split(",").map(t => t.trim()).filter(t => t.length > 0) : []
    }

    function addTag(id, tag) {
        const idx = root.indexOfId(id)
        const clean = String(tag || "").trim().toLowerCase().replace(/,/g, "")
        if (idx < 0 || !clean) return
        const list = root.tagsOf(id)
        if (list.indexOf(clean) >= 0) return
        list.push(clean)
        clipModel.setProperty(idx, "tagsCsv", list.join(","))
        root.metaVersion++
        root.persist()
    }

    function removeTag(id, tag) {
        const idx = root.indexOfId(id)
        const clean = String(tag || "").trim().toLowerCase()
        if (idx < 0 || !clean) return
        const list = root.tagsOf(id).filter(t => t !== clean)
        clipModel.setProperty(idx, "tagsCsv", list.join(","))
        root.metaVersion++
        root.persist()
    }

    function allTags() {
        const seen = {}
        const out = []
        for (let i = 0; i < clipModel.count; i++) {
            const raw = String(clipModel.get(i).tagsCsv || "")
            if (!raw) continue
            const parts = raw.split(",")
            for (let j = 0; j < parts.length; j++) {
                const t = parts[j].trim()
                if (t && !seen[t]) { seen[t] = true; out.push(t) }
            }
        }
        return out.sort()
    }

    // ---- Inline Edit ----
    function updateEntryText(id, newText) {
        const idx = root.indexOfId(id)
        if (idx < 0) return false
        const r = clipModel.get(idx)
        if (r.isImage || r.locked) return false
        const txt = String(newText || "")
        if (!txt.trim()) return false
        const oldBlob = String(r.blobPath || "")
        const urlFlag = root.isUrl(txt)
        const cType = ClipUtils.detectType(txt)
        let saveTxt = txt
        let nextBlob = ""
        let nextFullLen = 0
        if (txt.length > 8192) {
            nextBlob = root._writeBlob(id, txt)
            nextFullLen = txt.length
            saveTxt = txt.slice(0, 4096)
        } else if (oldBlob.length > 0) {
            root._deleteBlob(oldBlob)
        }
        clipModel.set(idx, {
            text: saveTxt,
            blobPath: nextBlob,
            fullLen: nextFullLen,
            isUrl: urlFlag,
            clipType: cType,
            codeLang: (cType === "code" || cType === "json") ? ClipUtils.codeLanguage(txt) : "",
            sensitive: ClipUtils.isSensitiveText(txt),
            domain: urlFlag ? root.extractDomain(txt) : ""
        })
        root.metaVersion++
        root.persist()
        return true
    }

    // ---- Diff Mark ----
    function toggleDiffMark(id) {
        root.diffMarkId = (root.diffMarkId === Number(id)) ? -1 : Number(id)
        root.metaVersion++
    }

    // ---- Send Clip to Notes ----
    function sendToNote(id) {
        const idx = root.indexOfId(id)
        if (idx < 0) return false
        const r = clipModel.get(idx)
        if (r.isImage) return false
        const txt = root.fullTextFor(id)
        if (!txt.trim()) return false
        const title = txt.trim().split("\n")[0].slice(0, 42) || "Clip Note"
        Notes.createNote(title, txt)
        Notifs.notifySystem("NOTES", "CREATED FROM CLIP", title, 1)
        return true
    }

    // ---- Smart Paste Stack (FIFO Queue) ----
    function stackPosition(id) {
        const idx = root.stackIds.indexOf(Number(id))
        return idx >= 0 ? (idx + 1) : 0
    }

    function toggleStack(id) {
        const nid = Number(id)
        const next = root.stackIds.slice()
        const pos = next.indexOf(nid)
        if (pos >= 0) next.splice(pos, 1)
        else next.push(nid)
        root.stackIds = next
        root.metaVersion++
    }

    function clearStack() {
        root.stackIds = []
        root.metaVersion++
    }

    function pasteNext() {
        if (root.stackIds.length === 0) return false
        const next = root.stackIds.slice()
        const id = next.shift()
        root.stackIds = next
        root.metaVersion++
        const idx = root.indexOfId(id)
        if (idx < 0) return root.pasteNext()
        const r = clipModel.get(idx)
        const rem = next.length
        if (r.isImage) {
            directPasteTimer.stop()
            root._pendingDirectPaste = "pasteImg"
            if (!root.copyImage(id)) root._pendingDirectPaste = ""
        } else {
            const txt = root.fullTextFor(id)
            if (!txt) return false
            root.pasteTextDirect(txt, "STACK (" + rem + " LEFT)", !!r.locked || !!r.sensitive)
        }
        return true
    }

    function pasteStackMerged(sep) {
        if (root.stackIds.length === 0) return false
        const joiner = sep !== undefined ? String(sep) : "\n"
        const parts = []
        for (let i = 0; i < root.stackIds.length; i++) {
            const idx = root.indexOfId(root.stackIds[i])
            if (idx < 0) continue
            const r = clipModel.get(idx)
            if (r.isImage || (r.locked && !root.isUnlocked(r.id))) continue
            const txt = root.fullTextFor(r.id)
            if (txt) parts.push(txt)
        }
        if (parts.length === 0) return false
        root.copyText(parts.join(joiner), "MERGED " + parts.length + " CLIPS", false)
        return true
    }

    function copyText(txt, label, isSecret) {
        const s = String(txt || "")
        if (s.length === 0) {
            if (!root._armingPaste) root._pendingDirectPaste = ""
            return
        }
        if (!root._armingPaste) {
            directPasteTimer.stop()
            root._pendingDirectPaste = ""
        }
        root.lastText = s
        root._lastImageHash = ""
        if (copyProc.running) {
            copyProc.queuedText = s
        } else {
            copyProc.queuedText = ""
            copyProc.pendingText = s
            copyProc.stdinEnabled = true
            copyProc.running = true
        }
        if (isSecret) {
            root._lastSecretCopied = s
            root._lastSeenWasSecret = true
            reclaimTimer.stop()
            secretClearTimer.restart()
            Notifs.notifySystem("VAULT", "COPIED SECRET", "Copied to clipboard (auto-clears in " + Math.round(Config.clipboardSecretClearMs / 1000) + "s).", 1)
        } else if (label) {
            root._lastSeenWasSecret = false
            secretClearTimer.stop()
            root._lastSecretCopied = ""
            Notifs.notifySystem("COPIED", label, s.length > 72 ? s.slice(0, 72) + "..." : s, 1)
        }
    }

    function copyImage(id) {
        const idx = indexOfId(id)
        if (idx < 0) return false
        const r = clipModel.get(idx)
        if (!r.isImage || !r.imagePath) return false
        root._lastImageHash = String(r.imgHash || "")
        root.lastText = ""
        root._lastSeenWasSecret = false
        reclaimTimer.stop()
        secretClearTimer.stop()
        root._lastSecretCopied = ""
        if (copyImgProc.running) copyImgProc.running = false
        copyImgProc.command = ["sh", "-c", "wl-copy --type image/png < \"$1\" >/dev/null 2>&1", "sh", String(r.imagePath)]
        copyImgProc.running = true
        Notifs.notifySystem("COPIED", "IMAGE", (r.imgWidth && r.imgHeight ? (r.imgWidth + "×" + r.imgHeight + " ") : "") + "PNG copied to clipboard", 1)
        return true
    }

    function copyTransformed(raw, kind, label) {
        const out = ClipUtils.transformText(kind, raw)
        if (out === null) {
            Notifs.notifySystem("CLIPBOARD", "TRANSFORM FAILED", "Could not apply " + String(label || kind), 1)
            return false
        }
        root.copyText(out, label || String(kind).toUpperCase(), false)
        return true
    }

    function openUrl(raw) {
        const s = String(raw || "").trim()
        if (!root.isUrl(s)) return
        const norm = s.toLowerCase().startsWith("www.") ? ("https://" + s) : s
        Quickshell.execDetached([root.launchScript, "--hint", "url", "--", "xdg-open", norm])
    }

    function openFile(path) {
        const p = String(path || "").trim()
        if (!p) return
        Quickshell.execDetached([root.launchScript, "--hint", "file", "--", "xdg-open", p])
    }

    Process {
        id: saveImgProc
        property string targetName: ""
        onExited: (code) => {
            const fn = saveImgProc.targetName
            saveImgProc.targetName = ""
            if (code === 0 && fn.length > 0) {
                Notifs.notifySystem("SAVED", "IMAGE SAVED", "Pictures/Clipboard/" + fn, 1)
            } else if (fn.length > 0) {
                Notifs.notifySystem("CLIPBOARD", "SAVE FAILED", "Could not write " + fn, 2)
            }
        }
    }

    function saveImageToPictures(id) {
        const idx = indexOfId(id)
        if (idx < 0 || saveImgProc.running) return
        const r = clipModel.get(idx)
        if (!r.isImage || !r.imagePath) return
        const home = Quickshell.env("HOME") || ""
        const outDir = home + "/Pictures/Clipboard"
        const fname = "clip-" + Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss") + ".png"
        saveImgProc.targetName = fname
        saveImgProc.command = ["sh", "-c", "mkdir -p \"$1\" && cp -n \"$2\" \"$1/$3\"", "sh", outDir, String(r.imagePath), fname]
        saveImgProc.running = true
    }

    function removeEntry(id) {
        const idx = indexOfId(id)
        if (idx < 0) return
        const r = clipModel.get(idx)
        if (r.locked && !root.isUnlocked(id)) return
        const wasImg = !!r.isImage
        const deadBlob = String(r.blobPath || "")
        if (idx === 0) {
            root.lastText = ""
            root._lastImageHash = ""
        }
        clipModel.remove(idx)
        root._deleteBlob(deadBlob)
        root._stripFromUiState(id)
        const nextMap = Object.assign({}, root.unlockedIds)
        const nextTxt = Object.assign({}, root.unlockedTexts)
        delete nextMap[String(id)]
        delete nextTxt[String(id)]
        root.unlockedIds = nextMap
        root.unlockedTexts = nextTxt
        root.unlockVersion++
        root.persist()
        if (wasImg) pruneTimer.restart()
    }

    function clearAll() {
        let removedImg = false
        for (let i = clipModel.count - 1; i >= 0; i--) {
            const r = clipModel.get(i)
            if (!r.favorite && !r.locked) {
                if (r.isImage) removedImg = true
                if (r.blobPath) root._deleteBlob(r.blobPath)
                root._stripFromUiState(r.id)
                clipModel.remove(i)
            }
        }
        if (clipModel.count > 0) {
            const top = clipModel.get(0)
            root.lastText = (!top.isImage && !top.locked) ? root.fullTextFor(top.id) : ""
            root._lastImageHash = top.isImage ? String(top.imgHash || "") : ""
        } else {
            root.lastText = ""
            root._lastImageHash = ""
        }
        root.persist()
        if (removedImg) pruneTimer.restart()
    }

    function imageCount() {
        let c = 0
        for (let i = 0; i < clipModel.count; i++) if (clipModel.get(i).isImage) c++
        return c
    }

    function linkCount() {
        let c = 0
        for (let i = 0; i < clipModel.count; i++) if (clipModel.get(i).isUrl) c++
        return c
    }
}
