pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Persistent notes store saved to ~/.local/share/dotz/notes.json so notes
// (and their countdown timers!) survive restarts and reboots until deleted.
Singleton {
    id: root

    property int nextId: 1
    property bool loaded: false
    property int selectedId: -1
    property string lastSavedText: ""
    property double tickNow: Date.now()

    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string storePath: storeDir + "/notes.json"

    property alias model: notesModel
    ListModel { id: notesModel }

    // Count how many notes currently have an active countdown timer (drives timer running state)
    property int activeTimerCount: 0

    readonly property bool notesVisible: ShellState.panel === "dashboard" && ShellState.dashboardTab === "notes"

    function earliestDueMs() {
        let best = 0
        for (let i = 0; i < notesModel.count; i++) {
            const due = Number(notesModel.get(i).timerDueAt) || 0
            if (due > 0 && (best === 0 || due < best)) best = due
        }
        return best
    }

    function armNextNoteTimer() {
        if (root.notesVisible) return
        const due = root.earliestDueMs()
        if (due <= 0) {
            noteOneShot.stop()
            return
        }
        noteOneShot.interval = Math.max(100, Math.min(3600000, due - Date.now() + 50))
        noteOneShot.restart()
    }

    function fireDueTimers() {
        const now = Date.now()
        root.tickNow = now
        let dirty = false
        for (let i = 0; i < notesModel.count; i++) {
            const r = notesModel.get(i)
            const due = Number(r.timerDueAt) || 0
            if (due > 0 && now >= due - 100) {
                const title = String(r.title || "NOTE")
                notesModel.setProperty(i, "timerDueAt", 0)
                notesModel.setProperty(i, "timerTotalMs", 0)
                dirty = true
                Notifs.notifySystem("NOTE TIMER", title, "Countdown finished!", 2)
                Quickshell.execDetached([
                    "sh", "-c",
                    "f='/usr/share/sounds/freedesktop/stereo/bell.oga'; [ -f \"$f\" ] || exit 0; " +
                    "if command -v pw-play >/dev/null 2>&1; then exec pw-play \"$f\"; fi; " +
                    "if command -v paplay >/dev/null 2>&1; then exec paplay \"$f\"; fi; " +
                    "if command -v canberra-gtk-play >/dev/null 2>&1; then exec canberra-gtk-play -f \"$f\"; fi; " +
                    "if command -v mpv >/dev/null 2>&1; then exec mpv --no-video --really-quiet \"$f\"; fi"
                ])
            }
        }
        if (dirty) {
            root.recountTimers()
            root.persist()
        }
        root.armNextNoteTimer()
    }

    function recountTimers() {
        let c = 0
        for (let i = 0; i < notesModel.count; i++) {
            if (Number(notesModel.get(i).timerDueAt) > 0) c++
        }
        root.activeTimerCount = c
        root.armNextNoteTimer()
    }

    onNotesVisibleChanged: {
        if (notesVisible) {
            noteOneShot.stop()
            root.tickNow = Date.now()
        } else {
            root.armNextNoteTimer()
        }
    }

    Timer {
        id: noteOneShot
        repeat: false
        onTriggered: root.fireDueTimers()
    }

    // 1s ticker runs ONLY while Notes tab is actually visible!
    Timer {
        id: noteTicker
        interval: 1000
        repeat: true
        running: root.activeTimerCount > 0 && root.notesVisible
        onTriggered: {
            const now = Date.now()
            root.tickNow = now
            let dirty = false
            for (let i = 0; i < notesModel.count; i++) {
                const r = notesModel.get(i)
                const due = Number(r.timerDueAt) || 0
                if (due > 0 && now >= due) {
                    const title = String(r.title || "NOTE")
                    notesModel.setProperty(i, "timerDueAt", 0)
                    notesModel.setProperty(i, "timerTotalMs", 0)
                    dirty = true
                    Notifs.notifySystem("NOTE TIMER", title, "Countdown finished!", 2)
                    Quickshell.execDetached([
                        "sh", "-c",
                        "f='/usr/share/sounds/freedesktop/stereo/bell.oga'; [ -f \"$f\" ] || exit 0; " +
                        "if command -v pw-play >/dev/null 2>&1; then exec pw-play \"$f\"; fi; " +
                        "if command -v paplay >/dev/null 2>&1; then exec paplay \"$f\"; fi; " +
                        "if command -v canberra-gtk-play >/dev/null 2>&1; then exec canberra-gtk-play -f \"$f\"; fi; " +
                        "if command -v mpv >/dev/null 2>&1; then exec mpv --no-video --really-quiet \"$f\"; fi"
                    ])
                }
            }
            if (dirty) {
                root.recountTimers()
                root.persist()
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
            if (notesModel.count === 0) {
                root.createNote("WELCOME", "Your dotz notes save automatically and survive reboots.\n\nClick + NEW to add another note, set a countdown timer below, or hit X to remove one.")
            }
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        if (!root.loaded) root.loadFromDisk()
        root.recountTimers()
        if (notesModel.count > 0 && root.selectedId < 0) {
            root.selectedId = notesModel.get(0).id
        }
    }

    function loadFromDisk() {
        if (root.loaded) return
        root.loaded = true
        const raw = storeFile.text()
        if (!raw || raw.trim().length === 0) return
        try {
            const data = JSON.parse(raw)
            notesModel.clear()
            const items = Array.isArray(data.items) ? data.items : []
            let maxId = 0
            const now = Date.now()
            for (let i = 0; i < items.length; i++) {
                const it = items[i]
                const id = Number(it.id) || (i + 1)
                if (id > maxId) maxId = id
                let due = Number(it.timerDueAt) || 0
                let total = Number(it.timerTotalMs) || 0
                if (due > 0 && due <= now) {
                    due = 0
                    total = 0
                }
                notesModel.append({
                    id: id,
                    title: String(it.title || "UNTITLED"),
                    body: String(it.body || ""),
                    updated: String(it.updated || ""),
                    timerDueAt: due,
                    timerTotalMs: total
                })
            }
            root.nextId = Math.max(Number(data.nextId) || 1, maxId + 1)
            root.recountTimers()
            if (notesModel.count > 0) root.selectedId = notesModel.get(0).id
        } catch (e) {
            console.warn("dotz: could not parse notes.json:", e)
        }
    }

    function persist() {
        const items = []
        for (let i = 0; i < notesModel.count; i++) {
            const r = notesModel.get(i)
            items.push({
                id: r.id,
                title: r.title,
                body: r.body,
                updated: r.updated,
                timerDueAt: Number(r.timerDueAt) || 0,
                timerTotalMs: Number(r.timerTotalMs) || 0
            })
        }
        try {
            storeFile.setText(JSON.stringify({ nextId: root.nextId, items: items }, null, 2))
            root.lastSavedText = "SAVED " + Qt.formatTime(new Date(), "HH:mm")
        } catch (e) {
            console.warn("dotz: failed saving notes.json:", e)
        }
    }

    function indexOfId(id) {
        for (let i = 0; i < notesModel.count; i++) {
            if (notesModel.get(i).id === id) return i
        }
        return -1
    }

    function getSelected() {
        const idx = indexOfId(root.selectedId)
        return idx >= 0 ? notesModel.get(idx) : null
    }

    function remainingMs(dueAt) {
        const due = Number(dueAt) || 0
        if (due <= 0) return 0
        return Math.max(0, due - root.tickNow)
    }

    function formatRemaining(ms) {
        const sec = Math.max(0, Math.ceil(ms / 1000))
        const h = Math.floor(sec / 3600)
        const m = Math.floor((sec % 3600) / 60)
        const s = sec % 60
        const mm = m < 10 ? "0" + m : String(m)
        const ss = s < 10 ? "0" + s : String(s)
        if (h > 0) return (h < 10 ? "0" + h : String(h)) + ":" + mm + ":" + ss
        return mm + ":" + ss
    }

    function createNote(title, body) {
        const id = root.nextId++
        const stamp = Qt.formatDate(new Date(), "MMM d") + " " + Qt.formatTime(new Date(), "HH:mm")
        notesModel.insert(0, {
            id: id,
            title: title || "NEW NOTE",
            body: body || "",
            updated: stamp,
            timerDueAt: 0,
            timerTotalMs: 0
        })
        root.selectedId = id
        root.persist()
        return id
    }

    function updateNote(id, title, body) {
        const idx = indexOfId(id)
        if (idx < 0) return
        const stamp = Qt.formatDate(new Date(), "MMM d") + " " + Qt.formatTime(new Date(), "HH:mm")
        notesModel.setProperty(idx, "title", title)
        notesModel.setProperty(idx, "body", body)
        notesModel.setProperty(idx, "updated", stamp)
        root.persist()
    }

    function setNoteTimer(id, minutes) {
        const idx = indexOfId(id)
        if (idx < 0) return
        const mins = Math.max(1, Math.min(1440, Math.round(Number(minutes) || 0)))
        const total = mins * 60000
        const now = Date.now()
        root.tickNow = now
        notesModel.setProperty(idx, "timerDueAt", now + total)
        notesModel.setProperty(idx, "timerTotalMs", total)
        root.recountTimers()
        root.persist()
    }

    function clearNoteTimer(id) {
        const idx = indexOfId(id)
        if (idx < 0) return
        notesModel.setProperty(idx, "timerDueAt", 0)
        notesModel.setProperty(idx, "timerTotalMs", 0)
        root.recountTimers()
        root.persist()
    }

    function removeNote(id) {
        const idx = indexOfId(id)
        if (idx < 0) return
        notesModel.remove(idx)
        root.recountTimers()
        if (root.selectedId === id) {
            root.selectedId = notesModel.count > 0 ? notesModel.get(Math.min(idx, notesModel.count - 1)).id : -1
        }
        root.persist()
    }
}
