import QtQuick
import qs.theme

// Beveled Classic Button — 100% reactive to ANY Color Theme!
Item {
    id: root
    property string text: ""
    property bool active: false
    property bool darkMode: false
    property int fontSize: 12
    property real minWidth: 72
    property real barHeight: 30
    signal clicked()

    implicitWidth: Math.max(root.minWidth, lbl.implicitWidth + 24)
    implicitHeight: root.barHeight

    readonly property bool hov: ma.containsMouse
    readonly property bool prs: ma.pressed
    readonly property bool accentState: hov && !active
    readonly property color bgCol: accentState ? Theme.accent
        : (active ? Theme.surfaceHover : (root.darkMode ? Theme.surfaceDeep : Theme.surface))
    readonly property color topBase: Theme.bevelLight
    readonly property color botBase: Theme.bevelDark
    readonly property color topCol: prs ? botBase : (accentState ? Qt.lighter(Theme.accent, 1.32) : (root.darkMode ? Theme.insetDark : topBase))
    readonly property color botCol: prs ? topBase : (accentState ? Qt.darker(Theme.accent, 1.42) : (root.darkMode ? Theme.insetLight : botBase))
    readonly property color txtCol: accentState ? Theme.onAccent : (root.darkMode ? Theme.text : Theme.uiText)

    Rectangle {
        anchors.fill: parent
        color: root.bgCol
        border.color: Theme.borderStrong
        border.width: 2

        Rectangle { x: 2; y: 2; width: Math.max(0, parent.width - 4); height: 2; color: root.topCol }
        Rectangle { x: 2; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: root.topCol }
        Rectangle { x: 2; y: parent.height - 4; width: Math.max(0, parent.width - 4); height: 2; color: root.botCol }
        Rectangle { x: parent.width - 4; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: root.botCol }

        Text {
            visible: root.accentState || root.darkMode || Theme.isSurfaceDark
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1
            anchors.verticalCenterOffset: 1 + (root.prs ? 1 : 0)
            text: root.text
            color: Theme.textShadow
            font.family: Theme.uiMonoFamily
            font.pixelSize: root.fontSize
            font.bold: true
            textFormat: Text.PlainText
        }
        Text {
            id: lbl
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.prs ? 1 : 0
            text: root.text
            color: root.txtCol
            font.family: Theme.uiMonoFamily
            font.pixelSize: root.fontSize
            font.bold: true
            textFormat: Text.PlainText
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
