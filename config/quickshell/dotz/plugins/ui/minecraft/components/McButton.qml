import QtQuick
import qs.theme
import qs.core.kit

// Beveled Classic Button — 100% reactive to ANY Color Theme!
// Supports text, crisp DotzIcon pure-QML pixel sprite, or both (zero emojis!).
Item {
    id: root
    property string text: ""
    property string iconKind: ""
    property real iconSize: 12
    property color iconColor: "transparent"
    property bool active: false
    property bool darkMode: false
    property int fontSize: 12
    property real minWidth: 72
    property real barHeight: 30
    signal clicked()

    implicitWidth: Math.max(root.minWidth, contentRow.implicitWidth + (root.text.length > 0 ? 18 : 12))
    implicitHeight: root.barHeight

    readonly property bool hov: ma.containsMouse
    readonly property bool prs: ma.pressed
    readonly property bool accentState: hov && !active
    readonly property color bgCol: accentState ? Theme.accent
        : (active ? Theme.surfaceHover : (root.darkMode ? Theme.track : Theme.surface))
    readonly property color topBase: Theme.bevelLight
    readonly property color botBase: Theme.bevelDark
    readonly property color topCol: prs ? botBase : (accentState ? Qt.lighter(Theme.accent, 1.32) : (root.darkMode ? Theme.insetDark : topBase))
    readonly property color botCol: prs ? topBase : (accentState ? Qt.darker(Theme.accent, 1.42) : (root.darkMode ? Theme.insetLight : botBase))
    readonly property color txtCol: accentState ? Theme.onAccent : (root.darkMode ? Theme.white : Theme.uiText)
    readonly property color effectiveIconColor: root.iconColor.a > 0 ? root.iconColor : root.txtCol

    Rectangle {
        anchors.fill: parent
        color: root.bgCol
        border.color: Theme.borderStrong
        border.width: 2

        Rectangle { x: 2; y: 2; width: Math.max(0, parent.width - 4); height: 2; color: root.topCol }
        Rectangle { x: 2; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: root.topCol }
        Rectangle { x: 2; y: parent.height - 4; width: Math.max(0, parent.width - 4); height: 2; color: root.botCol }
        Rectangle { x: parent.width - 4; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: root.botCol }

        Row {
            id: contentRow
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.prs ? 1 : 0
            spacing: 5

            DotzIcon {
                visible: root.iconKind.length > 0
                kind: root.iconKind
                size: root.iconSize
                color: root.effectiveIconColor
                anchors.verticalCenter: parent.verticalCenter
            }

            Item {
                visible: root.text.length > 0
                width: lbl.implicitWidth
                height: lbl.implicitHeight
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    visible: root.accentState || root.darkMode || Theme.isSurfaceDark
                    x: 1; y: 1
                    text: root.text
                    color: Theme.textShadow
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: root.fontSize
                    font.bold: true
                    textFormat: Text.PlainText
                }
                Text {
                    id: lbl
                    text: root.text
                    color: root.txtCol
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: root.fontSize
                    font.bold: true
                    textFormat: Text.PlainText
                }
            }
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
