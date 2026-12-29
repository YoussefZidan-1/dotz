import QtQuick
import qs.theme

// Neutral core Kit Button supporting variant: "default" | "primary" | "danger" | "ghost".
Rectangle {
    id: root

    property string text: ""
    property string iconKind: ""
    property string variant: "default"
    property bool active: false
    property bool enabled: true
    property bool compact: false

    signal clicked()

    readonly property bool hovered: btnM.containsMouse && root.enabled
    readonly property bool pressed: btnM.pressed && root.enabled

    readonly property color baseFill: root.variant === "primary" ? Theme.accent
        : (root.variant === "danger" ? Theme.danger
        : (root.variant === "ghost" ? "transparent"
        : (root.active ? Theme.surfaceHover : Theme.surface)))

    readonly property color fgColor: root.variant === "primary" ? Theme.onAccent
        : (root.variant === "danger" ? Theme.onDanger
        : (root.active ? Theme.text : Theme.uiText))

    implicitWidth: contentRow.implicitWidth + (root.compact ? 18 : 26)
    implicitHeight: root.compact ? 26 : 32
    radius: Theme.radius > 0 ? Math.max(2, Math.min(10, Theme.radius - 2)) : 0
    color: root.pressed ? Qt.darker(root.baseFill, 1.15)
        : (root.hovered ? (root.variant === "ghost" ? Theme.surfaceHover : Qt.lighter(root.baseFill, 1.12)) : root.baseFill)
    border.color: root.variant === "ghost" ? (root.hovered ? Theme.border : "transparent")
        : (root.active || root.hovered ? Theme.accent : Theme.border)
    border.width: 1
    opacity: root.enabled ? 1.0 : 0.45

    Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 120 } }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        DotzIcon {
            visible: root.iconKind.length > 0
            anchors.verticalCenter: parent.verticalCenter
            kind: root.iconKind
            size: root.compact ? 13 : 15
            color: root.fgColor
        }

        Text {
            visible: root.text.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.fgColor
            font.family: Theme.uiMonoFamily
            font.pixelSize: root.compact ? 11 : 12
            font.weight: Font.Medium
            textFormat: Text.PlainText
        }
    }

    MouseArea {
        id: btnM
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
