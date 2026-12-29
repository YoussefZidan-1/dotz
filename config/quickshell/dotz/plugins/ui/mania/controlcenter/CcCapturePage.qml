import QtQuick
import qs.theme
import qs.components
import qs.services

// Drill-in Capture Studio:
//   - 2x2 Screenshot cards (closes drawer cleanly before grim/slurp runs!)
//   - Screen Recorder FPS & Audio options (persisted to Config)
//   - Last Capture thumbnail preview (cache: false, sourceSize: 420x236) + Copy/Open/Reveal/Delete
Column {
    id: pg

    property var host: null
    width: parent ? parent.width : 420
    spacing: 10

    property bool confirmDelete: false
    onConfirmDeleteChanged: if (confirmDelete) confirmDisarm.restart()
    Timer { id: confirmDisarm; interval: 3500; onTriggered: pg.confirmDelete = false }

    // Screenshot 2x2 cards
    CcSectionCard {
        title: "SCREENSHOT (LOSSLESS PNG)"
        titleColor: Theme.gold

        Grid {
            width: parent.width
            columns: 2
            columnSpacing: 8
            rowSpacing: 8
            readonly property real cw: Math.floor((width - 8) / 2)

            CcActionBtn {
                width: parent.cw; height: 44; fontSize: 10
                label: "REGION AREA"
                onClicked: { ShellState.closePanel(); Screenshot.captureDelayed("region", 420) }
            }
            CcActionBtn {
                width: parent.cw; height: 44; fontSize: 10
                label: "ACTIVE WINDOW"
                onClicked: { ShellState.closePanel(); Screenshot.captureDelayed("window", 420) }
            }
            CcActionBtn {
                width: parent.cw; height: 44; fontSize: 10
                label: "FULL SCREEN"
                onClicked: { ShellState.closePanel(); Screenshot.captureDelayed("screen", 420) }
            }
            CcActionBtn {
                width: parent.cw; height: 44; fontSize: 10
                active: Screenshot.countdownSeconds > 0
                label: Screenshot.countdownSeconds > 0 ? ("CANCEL (" + Screenshot.countdownSeconds + "s)") : "3s TIMER SHOT"
                onClicked: {
                    if (Screenshot.countdownSeconds > 0) Screenshot.cancelTimer()
                    else { ShellState.closePanel(); Screenshot.captureWithTimer("screen", 3) }
                }
            }
        }
    }

    // Screen Recorder Card
    CcSectionCard {
        title: "SCREEN RECORDER (MP4)"
        titleColor: Screenshot.recording ? Theme.red : Theme.cyan

        Row {
            width: parent.width; spacing: 6
            Text { width: 46; anchors.verticalCenter: parent.verticalCenter; text: "FPS"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
            CcActionBtn { width: 78; height: 24; fontSize: 9; active: Screenshot.captureFps === 30; label: "30 FPS"; onClicked: Screenshot.setCaptureFps(30) }
            CcActionBtn { width: 78; height: 24; fontSize: 9; active: Screenshot.captureFps === 60; label: "60 FPS"; onClicked: Screenshot.setCaptureFps(60) }
        }

        Row {
            width: parent.width; spacing: 6
            Text { width: 46; anchors.verticalCenter: parent.verticalCenter; text: "AUDIO"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
            readonly property real aw: Math.floor((width - 52 - 12) / 3)
            CcActionBtn { width: parent.aw; height: 24; fontSize: 9; active: Screenshot.captureAudio === "none"; label: "SILENT"; onClicked: Screenshot.setCaptureAudio("none") }
            CcActionBtn { width: parent.aw; height: 24; fontSize: 9; active: Screenshot.captureAudio === "output"; label: "SYSTEM"; onClicked: Screenshot.setCaptureAudio("output") }
            CcActionBtn { width: parent.aw; height: 24; fontSize: 9; active: Screenshot.captureAudio === "both"; label: "SYS + MIC"; onClicked: Screenshot.setCaptureAudio("both") }
        }

        Row {
            width: parent.width; spacing: 6
            Text { width: 46; anchors.verticalCenter: parent.verticalCenter; text: "MODE"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
            readonly property real mw: Math.floor((width - 52 - 6) / 2)
            CcActionBtn { width: parent.mw; height: 24; fontSize: 9; active: Screenshot.captureBackend === "screen"; label: "FAST (SCREEN)"; onClicked: Screenshot.setCaptureBackend("screen") }
            CcActionBtn { width: parent.mw; height: 24; fontSize: 9; active: Screenshot.captureBackend === "portal"; label: "HIDE HUD (PORTAL)"; onClicked: Screenshot.setCaptureBackend("portal") }
        }

        Row {
            visible: Screenshot.recording
            width: parent.width; spacing: 6
            readonly property real rw: Math.floor((width - 6) / 2)
            CcActionBtn {
                width: parent.rw; height: 36; fontSize: 10
                active: Screenshot.recordingPaused
                label: Screenshot.recordingPaused ? "▶ RESUME" : "‖ PAUSE"
                onClicked: Screenshot.togglePauseRecording()
            }
            CcActionBtn {
                width: parent.rw; height: 36; fontSize: 10
                danger: true
                label: "■ STOP (" + Screenshot.recordingTimeText + ")"
                onClicked: Screenshot.toggleRecording()
            }
        }

        CcActionBtn {
            visible: !Screenshot.recording
            width: parent.width; height: 36; fontSize: 11
            active: true
            label: "● START RECORDING"
            onClicked: {
                ShellState.closePanel()
                Screenshot.toggleRecording()
            }
        }
    }

    // Last Capture Preview Card
    CcSectionCard {
        visible: Screenshot.lastShotPath.length > 0
        title: "LAST CAPTURE"
        titleColor: Theme.green

        Rectangle {
            width: parent.width
            height: 168
            color: Theme.ink
            border.color: Theme.gridLine
            border.width: 1
            clip: true

            Image {
                anchors.fill: parent
                anchors.margins: 4
                source: Screenshot.lastShotPath ? PluginManager.fileUrl(Screenshot.lastShotPath) : ""
                sourceSize.width: 420
                sourceSize.height: 236
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
            }
        }

        Text {
            width: parent.width; elide: Text.ElideMiddle; textFormat: Text.PlainText
            text: Screenshot.lastShotPath.split("/").pop()
            color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
        }

        Flow {
            width: parent.width; spacing: 6
            CcActionBtn { width: 82; height: 26; fontSize: 9; label: "COPY IMG"; onClicked: Screenshot.copyLastShotImage() }
            CcActionBtn { width: 82; height: 26; fontSize: 9; label: "COPY PATH"; onClicked: Screenshot.copyLastShotPath() }
            CcActionBtn { width: 62; height: 26; fontSize: 9; label: "OPEN"; onClicked: { ShellState.closePanel(); Screenshot.openLastShot() } }
            CcActionBtn { width: 66; height: 26; fontSize: 9; label: "FOLDER"; onClicked: { ShellState.closePanel(); Screenshot.revealLastShotFolder() } }
            CcActionBtn {
                width: pg.confirmDelete ? 88 : 66; height: 26; fontSize: 9
                danger: pg.confirmDelete
                label: pg.confirmDelete ? "CONFIRM DEL" : "DELETE"
                onClicked: {
                    if (!pg.confirmDelete) { pg.confirmDelete = true; return }
                    pg.confirmDelete = false
                    Screenshot.deleteLastShot()
                }
            }
        }
    }
}
