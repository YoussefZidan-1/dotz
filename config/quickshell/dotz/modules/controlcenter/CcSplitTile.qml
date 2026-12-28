import QtQuick
import qs.theme
import qs.components

// Slanted split-action Quick Setting tile (76% toggle hitzone / 24% drill-in › hitzone).
// Generous 58px height with 11px bold title + 10px status — zero clipped labels!
Slant {
    id: tile

    property string title: ""
    property string subtitle: ""
    property string glyph: ""
    property string iconKind: ""       // optional PixelIcon kind
    property bool active: false
    property bool hasSubpage: true
    property bool showSignal: false
    property int signalPct: 0
    property color accentColor: Theme.blue

    signal toggled()
    signal opened()
    signal contextClicked()

    height: 58
    slant: Theme.chromeIsSlanted ? 8 : 0
    fill: tile.active ? tile.accentColor : (mainM.containsMouse || subM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep)
    borderColor: tile.active ? Theme.gold : (mainM.containsMouse || subM.containsMouse ? Theme.cyan : Theme.gridLine)
    borderWidth: tile.active ? 2 : 1.5
    shadowVisible: Theme.chromeHasHardShadow
    shadowColor: tile.active ? Theme.ink : Theme.shadow
    shadowX: tile.active ? 3 : 2
    shadowY: tile.active ? 3 : 2
    lift: mainM.pressed ? -1 : ((mainM.containsMouse || subM.containsMouse) ? 1.5 : 0)
    padLeft: 10
    padRight: tile.hasSubpage ? 0 : 8

    Behavior on fill { enabled: !Config.reducedMotion; ColorAnimation { duration: 120 } }

    readonly property color fgMain: tile.active ? Theme.onAccent : Theme.uiText
    readonly property color fgSub: tile.active ? Qt.alpha(Theme.onAccent, 0.85) : Theme.uiTextSub

    Item {
        anchors.fill: parent

        // Left 76% toggle zone
        Item {
            id: leftZone
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: tile.hasSubpage ? Math.round(parent.width * 0.76) : parent.width

            Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Item {
                    width: 24
                    height: 24
                    anchors.verticalCenter: parent.verticalCenter

                    PixelIcon {
                        visible: tile.iconKind.length > 0 && !tile.showSignal
                        anchors.centerIn: parent
                        kind: tile.iconKind
                        size: 20
                    }
                    CcSignalBars {
                        visible: tile.showSignal
                        anchors.centerIn: parent
                        signalPct: tile.signalPct
                        activeColor: tile.active ? Theme.gold : Theme.cyan
                        idleColor: tile.active ? Qt.alpha(Theme.onAccent, 0.30) : Theme.track
                    }
                    Text {
                        visible: tile.iconKind.length === 0 && !tile.showSignal && tile.glyph.length > 0
                        anchors.centerIn: parent
                        text: tile.glyph
                        color: tile.active ? Theme.gold : Theme.cyan
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 15
                        font.bold: true
                    }
                }

                Column {
                    width: Math.max(40, parent.width - 32)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: tile.title
                        color: tile.fgMain
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: true
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }
                    Text {
                        width: parent.width
                        text: tile.subtitle
                        color: tile.fgSub
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }
                }
            }

            MouseArea {
                id: mainM
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (m) => {
                    if (m.button === Qt.RightButton) tile.contextClicked()
                    else tile.toggled()
                }
            }
        }

        // Right 24% drill-in zone
        Item {
            visible: tile.hasSubpage
            anchors.left: leftZone.right
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom

            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: parent.height - 16
                color: tile.active ? Qt.alpha(Theme.onAccent, 0.28) : Theme.gridLine
            }

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 1
                color: subM.containsMouse ? Qt.alpha(Theme.white, 0.14) : "transparent"
            }

            Text {
                anchors.centerIn: parent
                text: "›"
                color: tile.active ? Theme.gold : (subM.containsMouse ? Theme.cyan : Theme.uiTextSub)
                font.family: Theme.uiMonoFamily
                font.pixelSize: 17
                font.bold: true
            }

            MouseArea {
                id: subM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.opened()
            }
        }
    }
}
