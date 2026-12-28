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
    property int recordingSeconds: 0
    readonly property string recordingTimeText: {
        const s = Math.max(0, root.recordingSeconds)
        const m = Math.floor(s / 60)
        const sec = s % 60
        return (m < 10 ? "0" : "") + m + ":" + (sec < 10 ? "0" : "") + sec
    }
    property int countdownSeconds: 0
    property string lastShotPath: ""
    property bool busy: false

    readonly property int captureFps: Number(Config.get("capture.fps", 60)) === 30 ? 30 : 60
    readonly property string captureAudio: {
        const a = String(Config.get("capture.audio", "output") || "output")
        return (a === "none" || a === "both") ? a : "output"
    }

    function setCaptureFps(fps) {
        Config.setValue("capture.fps", Number(fps) === 30 ? 30 : 60)
    }

    function setCaptureAudio(audio) {
        const a = String(audio || "output")
        Config.setValue("capture.audio", (a === "none" || a === "both") ? a : "output")
    }

    property string _delayedMode: ""
    property string _countdownMode: ""

    Timer {
        id: recTick
        interval: 1000
        repeat: true
        running: root.recording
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
        if (proc.running) return
        delayTimer.stop()
        countdownTimer.stop()
        root.countdownSeconds = 0
        root.busy = true
        const m = String(mode || "region")
        if (m === "record-toggle") {
            proc.command = ["sh", root.scriptPath, "record-toggle", String(root.captureFps), root.captureAudio]
        } else {
            proc.command = ["sh", root.scriptPath, m]
        }
        proc.running = true
    }

    function captureDelayed(mode, delayMs) {
        if (proc.running) return
        root._delayedMode = String(mode || "region")
        delayTimer.interval = Math.max(50, Number(delayMs) || 400)
        delayTimer.restart()
    }

    function captureWithTimer(mode, secs) {
        if (proc.running) return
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

    function copyLastShotImage() {
        if (!root.lastShotPath) return
        Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < \"$1\"", "sh", root.lastShotPath])
        Notifs.notifySystem("SCREENSHOT", "COPIED IMAGE", root.lastShotPath.split("/").pop(), 1)
    }

    function copyLastShotPath() {
        if (!root.lastShotPath) return
        Clipboard.copyText(root.lastShotPath, "SHOT PATH", false)
    }

    function openLastShot() {
        if (!root.lastShotPath) return
        Clipboard.openFile(root.lastShotPath)
    }

    function revealLastShotFolder() {
        Quickshell.execDetached(["sh", root.scriptPath, "reveal", root.lastShotPath])
    }

    function deleteLastShot() {
        if (!root.lastShotPath || proc.running) return
        proc.command = ["sh", root.scriptPath, "delete", root.lastShotPath]
        proc.running = true
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const res = JSON.parse(raw)
                    if (!res.ok) {
                        if (res.error === "gsr_missing") {
                            Notifs.notifySystem("RECORDER", "MISSING DEPENDENCY", "Install gpu-screen-recorder to record.", 2)
                        } else if (res.error === "gsr_failed") {
                            Notifs.notifySystem("RECORDER", "FAILED TO START", "gpu-screen-recorder exited immediately.", 2)
                        }
                        return
                    }
                    if (res.deleted) {
                        root.lastShotPath = ""
                        Notifs.notifySystem("SCREENSHOT", "DELETED", "Removed last screenshot.", 1)
                    } else if (res.recording !== undefined) {
                        root.recording = !!res.recording
                        root.recordingSeconds = 0
                        Notifs.notifySystem(
                            "RECORDER",
                            root.recording ? "RECORDING STARTED" : "RECORDING SAVED",
                            root.recording ? ("Active at " + root.captureFps + " fps (" + root.captureAudio + ").") : "Saved to ~/Videos/Recordings/",
                            1
                        )
                    } else if (res.path) {
                        root.lastShotPath = String(res.path)
                        Notifs.notifySystem("SCREENSHOT", "COPIED & SAVED", root.lastShotPath.split("/").pop(), 1)
                    }
                } catch (e) {}
            }
        }
    }
}
