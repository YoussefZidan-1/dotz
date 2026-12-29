pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Persistent custom alarm clock service saved to ~/.local/share/dotz/alarms.json.
// Runs in the background even while the dashboard is closed, ringing with a
// real sound (pw-play) and showing the expressive AlarmRing popup.
Singleton {
    id: root

    property int nextId: 1
    property bool loaded: false
    property bool ringing: false
    property int ringAlarmId: -1
    property string ringLabel: ""
    property string ringTime: ""
    property int ringElapsedMs: 0
    property double snoozeDueAt: 0
    property string snoozeLabel: ""
    property bool hasEnabledAlarm: false

    function syncEnabled() {
        let found = false
        for (let i = 0; i < alarmsModel.count; i++) {
            if (alarmsModel.get(i).enabled) { found = true; break }
        }
        root.hasEnabledAlarm = found
        root.armNextTimer()
    }

    function nextAlarmDueMs() {
        const now = new Date()
        const nowMs = now.getTime()
        const today = root.dateKey(now)
        let best = 0
        if (root.snoozeDueAt > 0) best = root.snoozeDueAt
        for (let i = 0; i < alarmsModel.count; i++) {
            const r = alarmsModel.get(i)
            if (!r.enabled) continue
            const cand = new Date(now.getFullYear(), now.getMonth(), now.getDate(), r.hour, r.minute, 0, 0)
            if (cand.getTime() <= nowMs - 500 || r.lastFiredDate === today) {
                cand.setDate(cand.getDate() + 1)
            }
            const t = cand.getTime()
            if (best === 0 || t < best) best = t
        }
        return best
    }

    function armNextTimer() {
        const due = root.nextAlarmDueMs()
        if (due <= 0) {
            alarmShot.stop()
            return
        }
        // Cap at 1h so DST / suspend wakeups always resync accurately
        alarmShot.interval = Math.max(100, Math.min(3600000, due - Date.now() + 50))
        alarmShot.restart()
    }

    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string storePath: storeDir + "/alarms.json"
    readonly property string alarmSound: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"

    property alias model: alarmsModel
    ListModel { id: alarmsModel }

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

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        if (!root.loaded) root.loadFromDisk()
    }

    function pad2(n) {
        const v = Math.max(0, Math.floor(Number(n) || 0))
        return v < 10 ? "0" + v : String(v)
    }

    function dateKey(d) {
        return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate())
    }

    function loadFromDisk() {
        if (root.loaded) return
        root.loaded = true
        const raw = storeFile.text()
        if (!raw || raw.trim().length === 0) return
        try {
            const data = JSON.parse(raw)
            alarmsModel.clear()
            const items = Array.isArray(data.items) ? data.items : []
            let maxId = 0
            for (let i = 0; i < items.length; i++) {
                const it = items[i]
                const id = Number(it.id) || (i + 1)
                if (id > maxId) maxId = id
                alarmsModel.append({
                    id: id,
                    hour: Math.max(0, Math.min(23, Number(it.hour) || 0)),
                    minute: Math.max(0, Math.min(59, Number(it.minute) || 0)),
                    label: String(it.label || "ALARM"),
                    enabled: it.enabled !== false,
                    lastFiredDate: String(it.lastFiredDate || "")
                })
            }
            root.nextId = Math.max(Number(data.nextId) || 1, maxId + 1)
            const savedSnooze = Number(data.snoozeDueAt) || 0
            if (savedSnooze > Date.now()) {
                root.snoozeDueAt = savedSnooze
                root.snoozeLabel = String(data.snoozeLabel || "ALARM")
            } else {
                root.snoozeDueAt = 0
                root.snoozeLabel = ""
            }
            root.syncEnabled()
        } catch (e) {
            console.warn("dotz: could not parse alarms.json:", e)
        }
    }

    function persist() {
        const items = []
        for (let i = 0; i < alarmsModel.count; i++) {
            const r = alarmsModel.get(i)
            items.push({
                id: r.id,
                hour: r.hour,
                minute: r.minute,
                label: r.label,
                enabled: r.enabled,
                lastFiredDate: r.lastFiredDate
            })
        }
        try {
            storeFile.setText(JSON.stringify({
                nextId: root.nextId,
                snoozeDueAt: root.snoozeDueAt,
                snoozeLabel: root.snoozeLabel,
                items: items
            }, null, 2))
        } catch (e) {
            console.warn("dotz: failed saving alarms.json:", e)
        }
    }

    function indexOfId(id) {
        for (let i = 0; i < alarmsModel.count; i++) {
            if (alarmsModel.get(i).id === id) return i
        }
        return -1
    }

    function addAlarm(hour, minute, label) {
        const id = root.nextId++
        const h = ((Math.round(Number(hour) || 0) % 24) + 24) % 24
        const m = ((Math.round(Number(minute) || 0) % 60) + 60) % 60
        const lbl = String(label || "").trim().toUpperCase() || "ALARM"
        alarmsModel.insert(0, {
            id: id,
            hour: h,
            minute: m,
            label: lbl,
            enabled: true,
            lastFiredDate: ""
        })
        root.syncEnabled()
        root.persist()
        return id
    }

    function toggleAlarm(id) {
        const idx = indexOfId(id)
        if (idx < 0) return
        const next = !alarmsModel.get(idx).enabled
        alarmsModel.setProperty(idx, "enabled", next)
        if (next) alarmsModel.setProperty(idx, "lastFiredDate", "")
        root.syncEnabled()
        root.persist()
    }

    function removeAlarm(id) {
        const idx = indexOfId(id)
        if (idx < 0) return
        alarmsModel.remove(idx)
        root.syncEnabled()
        root.persist()
    }

    Process {
        id: chimeProc
        command: [
            "sh", "-c",
            "f=\"$1\"; [ -f \"$f\" ] || exit 0; " +
            "if command -v pw-play >/dev/null 2>&1; then exec pw-play \"$f\"; fi; " +
            "if command -v paplay >/dev/null 2>&1; then exec paplay \"$f\"; fi; " +
            "if command -v canberra-gtk-play >/dev/null 2>&1; then exec canberra-gtk-play -f \"$f\"; fi; " +
            "if command -v mpv >/dev/null 2>&1; then exec mpv --no-video --really-quiet \"$f\"; fi",
            "sh",
            root.alarmSound
        ]
    }

    function playChime() {
        chimeProc.running = false
        chimeProc.running = true
    }

    function triggerRing(id, timeStr, labelStr) {
        root.ringAlarmId = id
        root.ringTime = timeStr
        root.ringLabel = labelStr || "ALARM"
        root.ringElapsedMs = 0
        root.ringing = true
        root.playChime()
        ringLoop.restart()
        Notifs.notifySystem("ALARM", root.ringLabel, "Ringing at " + timeStr + "!", 2)
    }

    function stopRinging() {
        root.ringing = false
        root.ringElapsedMs = 0
        ringLoop.stop()
        chimeProc.running = false
    }

    function snooze(minutes) {
        const mins = Math.max(1, Math.round(Number(minutes) || 5))
        root.snoozeLabel = root.ringLabel || "ALARM"
        root.snoozeDueAt = Date.now() + mins * 60000
        root.armNextTimer()
        root.persist()
        root.stopRinging()
        Notifs.notifySystem("ALARM", "SNOOZED " + mins + "M", root.snoozeLabel + " will ring again soon.", 1)
    }

    function testRing() {
        const d = new Date()
        root.triggerRing(-1, root.pad2(d.getHours()) + ":" + root.pad2(d.getMinutes()), "TEST ALARM")
    }

    // Exact one-shot timer targeting next enabled/snoozed alarm (0 wakeups/hr idle!)
    Timer {
        id: alarmShot
        repeat: false
        onTriggered: {
            const d = new Date()
            const nowMs = d.getTime()
            if (root.snoozeDueAt > 0 && nowMs >= root.snoozeDueAt - 150) {
                const lbl = root.snoozeLabel || "ALARM"
                root.snoozeDueAt = 0
                root.snoozeLabel = ""
                root.persist()
                root.triggerRing(-1, root.pad2(d.getHours()) + ":" + root.pad2(d.getMinutes()), lbl)
                root.armNextTimer()
                return
            }
            const h = d.getHours()
            const m = d.getMinutes()
            const today = root.dateKey(d)
            let dirty = false
            const firedLabels = []
            let firstId = -1
            for (let i = 0; i < alarmsModel.count; i++) {
                const r = alarmsModel.get(i)
                if (r.enabled && r.hour === h && r.minute === m && r.lastFiredDate !== today) {
                    alarmsModel.setProperty(i, "lastFiredDate", today)
                    dirty = true
                    if (firstId < 0) firstId = r.id
                    firedLabels.push(r.label || "ALARM")
                }
            }
            if (dirty) {
                root.persist()
                root.triggerRing(firstId, root.pad2(h) + ":" + root.pad2(m), firedLabels.join(" + "))
            }
            root.armNextTimer()
        }
    }

    // Repeat the chime cleanly while ringing (auto-stops after 90s)
    Timer {
        id: ringLoop
        interval: 3200
        repeat: true
        running: root.ringing
        onTriggered: {
            root.ringElapsedMs += interval
            if (root.ringElapsedMs >= 90000) {
                root.stopRinging()
                return
            }
            root.playChime()
        }
    }
}
