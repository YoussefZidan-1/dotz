import QtQuick
import qs.theme

// Neutral core Kit ScrollBar attached to any Flickable.
Rectangle {
    id: root

    required property Flickable flick

    readonly property real ratio: root.flick && root.flick.contentHeight > 0
        ? Math.min(1, root.flick.height / root.flick.contentHeight) : 1
    readonly property bool needed: root.ratio < 0.995

    visible: root.needed
    anchors.right: root.flick ? root.flick.right : undefined
    anchors.top: root.flick ? root.flick.top : undefined
    anchors.bottom: root.flick ? root.flick.bottom : undefined
    anchors.rightMargin: 2
    anchors.topMargin: 2
    anchors.bottomMargin: 2
    width: 6
    radius: 3
    color: Qt.alpha(Theme.track, 0.55)

    Rectangle {
        width: parent.width
        height: Math.max(24, parent.height * root.ratio)
        y: root.flick && root.flick.contentHeight > root.flick.height
            ? Math.max(0, Math.min(parent.height - height,
                (root.flick.contentY / (root.flick.contentHeight - root.flick.height)) * (parent.height - height)))
            : 0
        radius: 3
        color: Theme.accent
    }
}
