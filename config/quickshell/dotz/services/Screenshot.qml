pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Headless Screenshot & Screen Recorder controller wrapping scripts/dotz-shot.sh
// (`grim` + `slurp` lossless PNG + `wl-copy` + `gpu-screen-recorder` toggle).
Singleton {
    id: root

    readonly property string scriptPath: Qt.resolvedUrl("../scripts/dotz-shot.sh").toString().replace(/^file:\/\//, "")
    property bool recording: false
    property string lastShotPath: ""
    property bool busy: false

    property string _delayedMode: ""

    Timer {
        id: delayTimer
        interval: 400
        onTriggered: {
            const m = root._delayedMode
            root._delayedMode = ""
            if (m) root.capture(m)
        }
    }

    function capture(mode) {
        if (proc.running) return
        delayTimer.stop()
        root.busy = true
        proc.command = ["sh", root.scriptPath, String(mode || "region")]
        proc.running = true
    }

    function captureDelayed(mode, delayMs) {
        if (proc.running) return
        root._delayedMode = String(mode || "region")
        delayTimer.interval = Math.max(50, Number(delayMs) || 400)
        delayTimer.restart()
    }

    function captureRegion() { root.capture("region") }
    function captureScreen() { root.capture("screen") }
    function captureWindow() { root.capture("window") }
    function toggleRecording() { root.capture("record-toggle") }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const res = JSON.parse(raw)
                    if (!res.ok) return
                    if (res.recording !== undefined) {
                        root.recording = !!res.recording
                        Notifs.notifySystem(
                            "RECORDER",
                            root.recording ? "RECORDING STARTED" : "RECORDING SAVED",
                            root.recording ? "Screen recording active (60 fps)." : "Saved to ~/Videos/Recordings/",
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
