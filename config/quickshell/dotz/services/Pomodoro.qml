pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Background-safe Pomodoro timer with persistent durations & golden-ring
// session counter, plus automatic Mania notification alerts on phase completion.
// Also holds persistent stopwatch state so ClockView doesn't lose elapsed time
// when switching tabs or closing the Dashboard.
Singleton {
    id: root

    property string mode: "focus"       // "focus", "short", "long"
    property int focusMinutes: 25
    property int shortMinutes: 5
    property int longMinutes: 15
    property int remainingSeconds: 25 * 60
    property int totalSeconds: 25 * 60
    property bool running: false
    property int completedSessions: 0
    property bool loaded: false

    // Shared stopwatch state (survives tab switches / Dashboard close)
    property bool swRunning: false
    property double swBaseMs: 0
    property double swStartMs: 0
    property int swElapsedMs: 0
    property var swLaps: []

    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string storePath: storeDir + "/pomodoro.json"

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

    function loadFromDisk() {
        if (root.loaded) return
        root.loaded = true
        const raw = storeFile.text()
        if (!raw || raw.trim().length === 0) return
        try {
            const d = JSON.parse(raw)
            if (d.focusMinutes !== undefined) root.focusMinutes = Math.max(1, Math.min(90, Math.round(Number(d.focusMinutes))))
            if (d.shortMinutes !== undefined) root.shortMinutes = Math.max(1, Math.min(30, Math.round(Number(d.shortMinutes))))
            if (d.longMinutes !== undefined) root.longMinutes = Math.max(5, Math.min(60, Math.round(Number(d.longMinutes))))
            if (d.completedSessions !== undefined) root.completedSessions = Math.max(0, Math.round(Number(d.completedSessions)))
            if (!root.running) {
                root.totalSeconds = durationFor(root.mode)
                root.remainingSeconds = root.totalSeconds
            }
        } catch (e) {}
    }

    function persist() {
        try {
            storeFile.setText(JSON.stringify({
                focusMinutes: root.focusMinutes,
                shortMinutes: root.shortMinutes,
                longMinutes: root.longMinutes,
                completedSessions: root.completedSessions
            }, null, 2))
        } catch (e) {}
    }

    function swToggle() {
        if (root.swRunning) {
            root.swBaseMs += Date.now() - root.swStartMs
            root.swElapsedMs = Math.round(root.swBaseMs)
            root.swRunning = false
        } else {
            root.swStartMs = Date.now()
            root.swRunning = true
        }
    }

    function swReset() {
        root.swRunning = false
        root.swBaseMs = 0
        root.swElapsedMs = 0
        root.swLaps = []
    }

    function swLap() {
        const cur = root.swRunning ? Math.round(root.swBaseMs + (Date.now() - root.swStartMs)) : root.swElapsedMs
        if (cur <= 0) return
        root.swLaps = [cur].concat(root.swLaps).slice(0, 20)
    }

    readonly property real progress: totalSeconds > 0 ? Math.max(0, Math.min(1, 1 - remainingSeconds / totalSeconds)) : 0
    readonly property string timeText: {
        const s = Math.max(0, remainingSeconds)
        const m = Math.floor(s / 60)
        const r = s % 60
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r
    }
    readonly property string modeLabel: mode === "focus" ? "FOCUS" : (mode === "short" ? "SHORT BREAK" : "LONG BREAK")

    function durationFor(m) {
        if (m === "short") return shortMinutes * 60
        if (m === "long") return longMinutes * 60
        return focusMinutes * 60
    }

    property double endTimeMs: 0

    function setMode(m) {
        root.running = false
        root.endTimeMs = 0
        root.mode = m
        root.totalSeconds = durationFor(m)
        root.remainingSeconds = root.totalSeconds
    }

    function adjustMinutes(delta) {
        if (root.mode === "focus") root.focusMinutes = Math.max(1, Math.min(90, root.focusMinutes + delta))
        else if (root.mode === "short") root.shortMinutes = Math.max(1, Math.min(30, root.shortMinutes + delta))
        else root.longMinutes = Math.max(5, Math.min(60, root.longMinutes + delta))
        const atFull = root.remainingSeconds >= root.totalSeconds
        root.totalSeconds = durationFor(root.mode)
        if (!root.running && atFull) {
            root.remainingSeconds = root.totalSeconds
        } else {
            root.remainingSeconds = Math.min(root.remainingSeconds, root.totalSeconds)
        }
        root.persist()
    }

    function toggle() {
        if (root.running) {
            if (root.endTimeMs > 0) {
                root.remainingSeconds = Math.max(0, Math.ceil((root.endTimeMs - Date.now()) / 1000))
            }
            root.endTimeMs = 0
            root.running = false
        } else {
            root.endTimeMs = Date.now() + Math.max(0, root.remainingSeconds) * 1000
            root.running = true
        }
    }

    function reset() {
        root.running = false
        root.endTimeMs = 0
        root.totalSeconds = durationFor(root.mode)
        root.remainingSeconds = root.totalSeconds
    }

    function skip() {
        root.completePhase(false)
    }

    function completePhase(notify) {
        root.running = false
        if (root.mode === "focus") {
            root.completedSessions++
            root.persist()
            const next = (root.completedSessions % 4 === 0) ? "long" : "short"
            if (notify) {
                Notifs.notifySystem("POMODORO", "ACT CLEAR! FOCUS DONE", "Ring earned (" + root.completedSessions + "). Time for a " + (next === "long" ? "long" : "short") + " break!", 1)
            }
            root.setMode(next)
        } else {
            if (notify) {
                Notifs.notifySystem("POMODORO", "BREAK OVER!", "Ready to jump back into Focus mode?", 2)
            }
            root.setMode("focus")
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.running
        onTriggered: {
            const left = root.endTimeMs > 0
                ? Math.max(0, Math.ceil((root.endTimeMs - Date.now()) / 1000))
                : Math.max(0, root.remainingSeconds - 1)
            if (left > 0) {
                root.remainingSeconds = left
            } else {
                root.remainingSeconds = 0
                root.endTimeMs = 0
                root.completePhase(true)
            }
        }
    }
}
