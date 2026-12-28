import QtQuick
import qs.theme

// Responsive title + description + control row for Settings pages.
// Automatically stacks controls below the label when narrow (< 560px) or when
// wrapControls is true. Supports search jump highlight glow & per-row reset.
Rectangle {
    id: sr

    property string title: ""
    property string desc: ""
    property string rowId: ""
    property bool wrapControls: false
    property bool modified: false
    property bool highlighted: false
    default property alias control: ctrlSlot.data

    signal resetRequested()

    readonly property bool stacked: sr.wrapControls || sr.width < 560

    width: parent ? parent.width : 400
    height: sr.stacked
        ? (textCol.implicitHeight + ctrlRowWrap.implicitHeight + 14)
        : Math.max(40, textCol.implicitHeight + 10, ctrlRowWrap.implicitHeight + 8)
    radius: Theme.chromeIsSlanted ? 0 : 6
    color: sr.highlighted ? Qt.alpha(Theme.gold, 0.14) : "transparent"
    border.color: sr.highlighted ? Theme.gold : "transparent"
    border.width: sr.highlighted ? 1.5 : 0

    Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 220 } }
    Behavior on border.color { enabled: !Config.reducedMotion; ColorAnimation { duration: 220 } }

    Column {
        id: textCol
        anchors.left: parent.left
        anchors.leftMargin: sr.highlighted ? 8 : 0
        anchors.right: sr.stacked ? parent.right : ctrlRowWrap.left
        anchors.rightMargin: sr.stacked ? (sr.highlighted ? 8 : 0) : 16
        y: sr.stacked ? 4 : Math.round((parent.height - implicitHeight) / 2)
        spacing: 2

        Text {
            width: parent.width
            text: sr.title
            elide: Text.ElideRight
            color: sr.highlighted ? Theme.gold : Theme.uiText
            font.family: Theme.uiMonoFamily
            font.pixelSize: 13
            font.bold: true
            textFormat: Text.PlainText
        }
        Text {
            visible: sr.desc.length > 0
            width: parent.width
            text: sr.desc
            wrapMode: Text.Wrap
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            textFormat: Text.PlainText
        }
    }

    Row {
        id: ctrlRowWrap
        anchors.right: sr.stacked ? undefined : parent.right
        anchors.rightMargin: sr.highlighted && !sr.stacked ? 8 : 0
        anchors.left: sr.stacked ? parent.left : undefined
        anchors.leftMargin: sr.stacked && sr.highlighted ? 8 : 0
        y: sr.stacked ? (textCol.y + textCol.implicitHeight + 8) : Math.round((parent.height - implicitHeight) / 2)
        spacing: 8

        Rectangle {
            visible: sr.modified
            width: 24
            height: 24
            radius: Theme.chromeIsSlanted ? 0 : 4
            anchors.verticalCenter: parent.verticalCenter
            color: rstM.containsMouse ? Theme.surfaceHover : "transparent"
            border.color: rstM.containsMouse ? Theme.gold : Theme.gridLine
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: "↺"
                color: rstM.containsMouse ? Theme.gold : Theme.uiTextSub
                font.family: Theme.uiMonoFamily
                font.pixelSize: 12
            }
            MouseArea {
                id: rstM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sr.resetRequested()
            }
        }

        Row {
            id: ctrlSlot
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
        }
    }
}
