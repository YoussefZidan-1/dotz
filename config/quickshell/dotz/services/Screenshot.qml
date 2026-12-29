pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.services

// Headless Screenshot & Screen Recorder controller wrapping scripts/dotz-shot.sh
// (`grim` + `slurp` lossless PNG + `wl-copy` + `gpu-screen-recorder` toggle).
Singleton {
    id: root

    readonly property string scriptPath: Qt.resolvedUrl("../scripts/dotz-shot.sh").toString().replace(/^file:\/\//, "")
    property bool recording: false
    property bool recordingPaused: false
    property int recordingSeconds: 0
    property int flashToken: 0
    readonly property string recordingTimeText: {
        const s = Math.max(0, root.recordingSeconds)
        const m = Math.floor(s / 60)
        const sec = s % 60
        return (m < 10 ? "0" : "") + m + ":" + (sec < 10 ? "0" : "") + sec
    }
    property int countdownSeconds: 0
    property string lastShotPath: ""
    property string lastRecordingPath: ""
    property bool busy: false

    readonly property int captureFps: Number(Config.get("capture.fps", 60)) === 30 ? 30 : 60
    readonly property string captureAudio: {
        const a = String(Config.get("capture.audio", "output") || "output")
        return (a === "none" || a === "both") ? a : "output"
    }
    readonly property string captureBackend: {
        const b = String(Config.get("capture.backend", "screen") || "screen")
        return b === "portal" ? "portal" : "screen"
    }

    function setCaptureFps(fps) {
        Config.setValue("capture.fps", Number(fps) === 30 ? 30 : 60)
    }

    function setCaptureAudio(audio) {
        const a = String(audio || "output")
        Config.setValue("capture.audio", (a === "none" || a === "both") ? a : "output")
    }

    function setCaptureBackend(backend) {
        Config.setValue("capture.backend", String(backend) === "portal" ? "portal" : "screen")
    }

    property string _delayedMode: ""
    property string _countdownMode: ""
    property string _pendingShotMode: ""
    property string _pendingRecMode: ""

    Timer {
        id: recTick
        interval: 1000
        repeat: true
        running: root.recording && !root.recordingPaused
        onTriggered: root.recordingSeconds++
    }

    Timer {
        id: delayTimer
        interval: 400
        onTriggered: {
            const m = root._delayedMode
            root._delayedMode = ""
            if (m) root.capture(m)
        }
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdownSeconds--
            if (root.countdownSeconds <= 0) {
                stop()
                const m = root._countdownMode
                root._countdownMode = ""
                if (m) root.capture(m)
            }
        }
    }

    function capture(mode) {
        const m = String(mode || "region")
        if (m === "record-toggle" || m === "record-pause" || m === "record-status") {
            if (recProc.running) return
            root._pendingRecMode = m
            if (m === "record-toggle") {
                recProc.command = ["sh", root.scriptPath, "record-toggle", String(root.captureFps), root.captureAudio, root.captureBackend]
            } else {
                recProc.command = ["sh", root.scriptPath, m]
            }
            recProc.running = true
            return
        }
        delayTimer.stop()
        countdownTimer.stop()
        root.countdownSeconds = 0
        if (shotProc.running) {
            Quickshell.execDetached(["pkill", "-x", "slurp"])
            return
        }
        root.busy = true
        root._pendingShotMode = m
        shotProc.command = ["sh", root.scriptPath, m]
        shotProc.running = true
    }

    function captureDelayed(mode, delayMs) {
        root._delayedMode = String(mode || "region")
        delayTimer.interval = Math.max(50, Number(delayMs) || 400)
        delayTimer.restart()
    }

    function captureWithTimer(mode, secs) {
        const s = Math.max(1, Math.min(10, Math.round(Number(secs) || 3)))
        root._countdownMode = String(mode || "screen")
        root.countdownSeconds = s
        countdownTimer.restart()
    }

    function cancelTimer() {
        countdownTimer.stop()
        root.countdownSeconds = 0
        root._countdownMode = ""
    }

    function captureRegion() { root.capture("region") }
    function captureScreen() { root.capture("screen") }
    function captureWindow() { root.capture("window") }
    function toggleRecording() { root.capture("record-toggle") }
    function togglePauseRecording() { if (root.recording) root.capture("record-pause") }
    function syncRecordingStatus() { root.capture("record-status") }

    Component.onCompleted: root.syncRecordingStatus()

    function copyLastShotImage() {
        if (!root.lastShotPath) return
        Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < \"$1\"", "sh", root.lastShotPath])
        Notifs.notifySystem("SCREENSHOT", "COPIED IMAGE", root.lastShotPath.split("/").pop(), 1)
    }

    function copyLastShotPath() {
        if (!root.lastShotPath) return
        Clipboard.copyText(root.lastShotPath, "SHOT PATH", false)
    }

    function openPath(p) {
        if (!p) return
        Clipboard.openFile(p)
    }

    function openLastShot() {
        root.openPath(root.lastShotPath)
    }

    function revealPathFolder(p) {
        Quickshell.execDetached(["sh", root.scriptPath, "reveal", p || root.lastShotPath])
    }

    function revealLastShotFolder() {
        root.revealPathFolder(root.lastShotPath)
    }

    function deleteLastShot() {
        if (!root.lastShotPath || shotProc.running) return
        root._pendingShotMode = "delete"
        shotProc.command = ["sh", root.scriptPath, "delete", root.lastShotPath]
        shotProc.running = true
    }

    Process {
        id: shotProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false
                root._pendingShotMode = ""
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const res = JSON.parse(raw)
                    if (!res.ok) {
                        if (res.error === "no_active_window") {
                            Notifs.notifySystem("SCREENSHOT", "NO ACTIVE WINDOW", "Focus a window first.", 2)
                        } else if (res.error === "jq_missing") {
                            Notifs.notifySystem("SCREENSHOT", "MISSING DEPENDENCY", "Install jq for active window capture.", 2)
                        }
                        return
                    }
                    if (res.deleted) {
                        root.lastShotPath = ""
                        Notifs.notifySystem("SCREENSHOT", "DELETED", "Removed last screenshot.", 1)
                    } else if (res.path) {
                        const savedShot = String(res.path)
                        root.lastShotPath = savedShot
                        root.flashToken++
                        Notifs.notifyRich({
                            appName: "SCREENSHOT",
                            summary: "COPIED & SAVED",
                            body: savedShot.split("/").pop(),
                            image: savedShot,
                            urgency: 1,
                            expireMs: 6000,
                            actions: [
                                { text: "OPEN", run: () => root.openPath(savedShot) },
                                { text: "FOLDER", run: () => root.revealPathFolder(savedShot) },
                                { text: "COPY", run: () => root.copyLastShotImage() }
                            ]
                        })
                    }
                } catch (e) {}
            }
        }
        onExited: {
            root.busy = false
            root._pendingShotMode = ""
        }
    }

    Process {
        id: recProc
        stdout: StdioCollector {
            onStreamFinished: {
                const mode = root._pendingRecMode
                root._pendingRecMode = ""
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const res = JSON.parse(raw)
                    if (!res.ok) {
                        if (res.error === "gsr_missing") {
                            Notifs.notifySystem("RECORDER", "MISSING DEPENDENCY", "Install gpu-screen-recorder to record.", 2)
                        } else if (res.error === "gsr_failed") {
                            Notifs.notifySystem("RECORDER", "FAILED TO START", "gpu-screen-recorder exited immediately.", 2)
                        } else if (res.error === "not_recording") {
                            root.recording = false
                            root.recordingPaused = false
                        }
                        return
                    }
                    if (mode === "record-pause" && res.paused !== undefined) {
                        root.recordingPaused = !!res.paused
                        Notifs.notifySystem(
                            "RECORDER",
                            root.recordingPaused ? "RECORDING PAUSED" : "RECORDING RESUMED",
                            root.recordingPaused ? ("Paused at " + root.recordingTimeText) : ("Resumed at " + root.recordingTimeText),
                            1
                        )
                    } else if (mode === "record-status" && res.recording !== undefined) {
                        root.recording = !!res.recording
                        root.recordingPaused = !!res.paused
                        if (res.elapsedSec !== undefined) root.recordingSeconds = Math.max(0, Math.round(Number(res.elapsedSec) || 0))
                        if (res.path) root.lastRecordingPath = String(res.path)
                    } else if (res.recording !== undefined) {
                        const wasRec = root.recording
                        root.recording = !!res.recording
                        root.recordingPaused = false
                        root.recordingSeconds = 0
                        if (res.path) root.lastRecordingPath = String(res.path)
                        if (root.recording) {
                            const hiddenNote = (res.backend === "portal")
                                ? "HUD hidden in recording (portal)."
                                : "Use the pill or tray to pause/stop."
                            Notifs.notifySystem(
                                "RECORDER",
                                "RECORDING STARTED",
                                root.captureFps + " fps · " + root.captureAudio + " · " + hiddenNote,
                                1
                            )
                        } else if (wasRec || res.path) {
                            const saved = root.lastRecordingPath
                            const fname = saved ? saved.split("/").pop() : "Saved to ~/Videos/Recordings/"
                            Notifs.notifyRich({
                                appName: "RECORDER",
                                summary: "RECORDING SAVED",
                                body: fname,
                                urgency: 1,
                                expireMs: 6500,
                                actions: saved ? [
                                    { text: "OPEN", run: () => root.openPath(saved) },
                                    { text: "FOLDER", run: () => root.revealPathFolder(saved) }
                                ] : []
                            })
                        }
                    }
                } catch (e) {}
            }
        }
        onExited: {
            root._pendingRecMode = ""
        }
    }
}
