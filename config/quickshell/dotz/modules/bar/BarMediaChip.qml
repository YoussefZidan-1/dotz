import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../utils/barWidgets.js" as BarWidgets

// Always-visible compact media chip on the right side of the Bar:
// Left click = mini MediaPopup, Right click = full SOUND TEST tab, Middle = play/pause.
Slant {
    id: mediaChip
    property bool compact: false
    property bool animActive: true

    implicitWidth: compact ? 48 : Math.min(180, mediaRow.implicitWidth + 28)
    implicitHeight: 30
    width: implicitWidth
    height: implicitHeight
    slant: 9
    fill: Theme.ink
    shadowVisible: mediaMouse.containsMouse || ShellState.panel === "mediaPopup"
    shadowColor: Theme.crimson
    shadowX: 4
    shadowY: 4
    lift: mediaMouse.containsMouse || ShellState.panel === "mediaPopup" ? 2 : 0

    Row {
        id: mediaRow
        anchors.centerIn: parent
        spacing: mediaChip.compact ? 0 : 7

        EqBars {
            width: implicitWidth
            height: 14
            playing: Media.playing
            animActive: mediaChip.animActive
            bars: 4
            barWidth: 3
            gap: 2
            color: Theme.gold
            idleColor: Media.hasPlayer ? Theme.muted : Theme.textDim
            anchors.verticalCenter: parent.verticalCenter
        }
        CutoutText {
            visible: !mediaChip.compact
            width: 108
            text: Media.hasPlayer ? (Media.title.length > 0 ? Media.title : "NO TITLE") : "SOUND TEST"
            uppercase: true
            elide: Text.ElideRight
            color: Media.hasPlayer ? Theme.white : Theme.textSub
            outlineColor: Theme.ink
            shadowColor: Theme.ink
            outlineWidth: 1.8
            shadowX: 1
            shadowY: 1.5
            shadowSteps: 1
            font.family: Theme.displayFamily
            font.pixelSize: 13
            font.weight: Theme.weightHeavy
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: mediaMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (m) => {
            const act = BarWidgets.mediaClickAction(m.button === Qt.RightButton, m.button === Qt.MiddleButton)
            if (act === "soundTest") {
                if (ShellState.panel === "dashboard" && ShellState.dashboardTab === "media")
                    ShellState.closePanel()
                else
                    ShellState.openDashboardTab("media")
            } else if (act === "toggle") {
                Media.toggle()
            } else {
                ShellState.togglePanel("mediaPopup")
            }
        }
    }
}
