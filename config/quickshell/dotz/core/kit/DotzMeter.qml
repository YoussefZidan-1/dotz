import QtQuick
import qs.theme

// Neutral core Kit Meter (continuous or segmented progress bar).
Item {
    id: root

    property real value: 0
    property int segments: 0
    property color color: Theme.accent
    property bool charging: false
    property bool showText: false
    property string centerText: ""

    readonly property real clamped: Math.max(0, Math.min(1, Number(root.value) || 0))

    implicitWidth: 140
    implicitHeight: 16

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius > 0 ? 4 : 0
        color: Theme.track
        border.color: Theme.border
        border.width: 1
        clip: true

        Rectangle {
            visible: root.segments <= 0
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.round(parent.width * root.clamped)
            color: root.charging ? Theme.success : root.color
            Behavior on width { enabled: !Config.reducedMotion; NumberAnimation { duration: 180 } }
        }

        Row {
            visible: root.segments > 0
            anchors.fill: parent
            anchors.margins: 2
            spacing: 2
            Repeater {
                model: root.segments
                Rectangle {
                    required property int index
                    readonly property bool lit: (index + 1) / Math.max(1, root.segments) <= root.clamped + 0.001
                    width: Math.max(2, (parent.width - Math.max(0, root.segments - 1) * 2) / Math.max(1, root.segments))
                    height: parent.height
                    radius: Theme.radius > 0 ? 2 : 0
                    color: lit ? (root.charging ? Theme.success : root.color) : Qt.alpha(Theme.surface, 0.45)
                }
            }
        }

        Text {
            visible: root.showText
            anchors.centerIn: parent
            text: root.centerText.length > 0 ? root.centerText : (Math.round(root.clamped * 100) + "%")
            color: Theme.uiText
            font.family: Theme.uiMonoFamily
            font.pixelSize: 9
            font.bold: true
            textFormat: Text.PlainText
        }
    }
}
