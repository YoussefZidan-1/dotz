import QtQuick
import qs.theme

// Neutral core Kit Toggle switch — smooth pill with contrast-safe knob.
Rectangle {
    id: root

    property bool checked: false
    property bool enabled: true

    signal toggled()

    implicitWidth: 44
    implicitHeight: 24
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radius > 0 ? height / 2 : 0
    color: root.checked ? Theme.success : Theme.track
    border.color: root.checked ? Theme.successDeep : Theme.border
    border.width: 1
    opacity: root.enabled ? 1.0 : 0.45

    Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 140 } }

    Rectangle {
        width: 18
        height: 18
        radius: Theme.radius > 0 ? 9 : 0
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? (parent.width - width - 3) : 3
        color: Theme.white
        border.color: Theme.border
        border.width: 1

        Behavior on x { enabled: !Config.reducedMotion; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
