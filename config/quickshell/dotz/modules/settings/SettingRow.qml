import QtQuick
import qs.theme

// Responsive title + description + control row for Settings pages.
// Automatically stacks controls cleanly below the label whenever narrow OR when
// controls would crowd the text. Never lets controls collide with titles.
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

    property int _ctrlRev: 0
    // Measure natural single-row width of controls from implicitWidth (zero binding loops!)
    readonly property real naturalCtrlW: {
        const _rev = sr._ctrlRev
        let w = sr.modified ? 32 : 0
        const kids = ctrlSlot.children
        let count = 0
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i]
            if (!k || !k.visible) continue
            const kw = Math.max(k.implicitWidth || 0, k.width || 0)
            if (count > 0) w += ctrlSlot.spacing
            w += kw
            count++
        }
        return w
    }
    Component.onCompleted: Qt.callLater(() => sr._ctrlRev++)
    onWidthChanged: sr._ctrlRev++
    readonly property bool stacked: sr.wrapControls
        || sr.width < 560
        || (sr.naturalCtrlW > Math.max(150, sr.width * 0.45))

    width: parent ? parent.width : 400
    height: sr.stacked
        ? (textCol.implicitHeight + ctrlArea.height + 20)
        : Math.max(44, textCol.implicitHeight + 12, ctrlArea.height + 10)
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
        anchors.right: sr.stacked ? parent.right : ctrlArea.left
        anchors.rightMargin: sr.stacked ? (sr.highlighted ? 8 : 0) : 16
        y: sr.stacked ? 6 : Math.round((parent.height - implicitHeight) / 2)
        spacing: 2

        Text {
            width: parent.width
            text: sr.title
            wrapMode: Text.WordWrap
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
            wrapMode: Text.WordWrap
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            textFormat: Text.PlainText
        }
    }

    Item {
        id: ctrlArea
        anchors.right: parent.right
        anchors.rightMargin: sr.highlighted ? 8 : 0
        anchors.left: sr.stacked ? parent.left : undefined
        anchors.leftMargin: sr.stacked && sr.highlighted ? 8 : 0
        width: sr.stacked
            ? Math.max(0, sr.width - (sr.highlighted ? 16 : 0))
            : Math.min(Math.max(0, sr.width * 0.56), sr.naturalCtrlW)
        height: Math.max(sr.modified ? 24 : 0, ctrlSlot.implicitHeight)
        y: sr.stacked
            ? (textCol.y + textCol.implicitHeight + 8)
            : Math.round((parent.height - height) / 2)

        Rectangle {
            id: rstBtn
            visible: sr.modified
            width: 24
            height: 24
            radius: Theme.chromeIsSlanted ? 0 : 4
            anchors.left: parent.left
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

        Flow {
            id: ctrlSlot
            anchors.left: sr.modified ? rstBtn.right : parent.left
            anchors.leftMargin: sr.modified ? 8 : 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            onChildrenChanged: sr._ctrlRev++
            layoutDirection: sr.stacked ? Qt.LeftToRight : Qt.RightToLeft
            spacing: 8
        }
    }
}
