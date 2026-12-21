pragma Singleton
import QtQuick
import Quickshell
import qs.services

// Background-safe Pomodoro timer with golden-ring session counter and
// automatic Mania notification alerts when a phase completes.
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

    function setMode(m) {
        root.running = false
        root.mode = m
        root.totalSeconds = durationFor(m)
        root.remainingSeconds = root.totalSeconds
    }

    function adjustMinutes(delta) {
        if (root.mode === "focus") root.focusMinutes = Math.max(1, Math.min(90, root.focusMinutes + delta))
        else if (root.mode === "short") root.shortMinutes = Math.max(1, Math.min(30, root.shortMinutes + delta))
        else root.longMinutes = Math.max(5, Math.min(60, root.longMinutes + delta))
        if (!root.running) {
            root.totalSeconds = durationFor(root.mode)
            root.remainingSeconds = root.totalSeconds
        }
    }

    function toggle() {
        root.running = !root.running
    }

    function reset() {
        root.running = false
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
            const next = (root.completedSessions % 4 === 0) ? "long" : "short"
            if (notify) {
                Notifs.pushTest("POMODORO", "ACT CLEAR! FOCUS DONE", "Ring earned (" + root.completedSessions + "). Time for a " + (next === "long" ? "long" : "short") + " break!", 1)
            }
            root.setMode(next)
        } else {
            if (notify) {
                Notifs.pushTest("POMODORO", "BREAK OVER!", "Ready to jump back into Focus mode?", 2)
            }
            root.setMode("focus")
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.running
        onTriggered: {
            if (root.remainingSeconds > 1) {
                root.remainingSeconds--
            } else {
                root.remainingSeconds = 0
                root.completePhase(true)
            }
        }
    }
}
