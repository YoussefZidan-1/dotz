import QtQuick
import qs.theme

// Neutral core Kit Card container.
Rectangle {
    id: root

    property real padding: 14
    property bool highlighted: false
    property color accentColor: Theme.accent
    default property alias content: inner.data

    width: parent ? parent.width : 320
    implicitHeight: inner.childrenRect.height + root.padding * 2
    radius: Math.max(6, Math.min(12, Theme.radius > 0 ? Theme.radius : 8))
    color: Theme.surfaceDeep
    border.color: root.highlighted ? root.accentColor : Theme.border
    border.width: root.highlighted ? 1.5 : 1

    Behavior on border.color { enabled: !Config.reducedMotion; ColorAnimation { duration: 160 } }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: root.padding
    }
}
