import QtQuick
import qs.theme

// Neutral core Kit Slider (0..1) with smooth track, optional icon/label & wheel support.
Item {
    id: root

    property real value: 0
    property string text: ""
    property string valueText: ""
    property string iconKind: ""
    property color accentColor: Theme.accent
    property bool wheelEnabled: true
    property bool active: true

    signal moved(real v)

    readonly property real clamped: Math.max(0, Math.min(1, Number(root.value) || 0))

    implicitWidth: 220
    implicitHeight: (root.text.length > 0 || root.valueText.length > 0) ? 40 : 24

    Row {
        id: hdr
        visible: root.text.length > 0 || root.valueText.length > 0 || root.iconKind.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 6

        DotzIcon {
            visible: root.iconKind.length > 0
            anchors.verticalCenter: parent.verticalCenter
            kind: root.iconKind
            size: 14
            color: Theme.uiTextSub
        }

        Text {
            width: Math.max(40, hdr.width - valLbl.implicitWidth - (root.iconKind.length > 0 ? 28 : 8))
            elide: Text.ElideRight
            text: root.text
            color: Theme.uiText
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            textFormat: Text.PlainText
        }

        Text {
            id: valLbl
            text: root.valueText
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            font.bold: true
            textFormat: Text.PlainText
        }
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        height: 6
        radius: Theme.radius > 0 ? 3 : 0
        color: Theme.track

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.round(parent.width * root.clamped)
            radius: Theme.radius > 0 ? 3 : 0
            color: root.accentColor
        }

        Rectangle {
            width: 14
            height: 14
            radius: Theme.radius > 0 ? 7 : 0
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(parent.width * root.clamped) - width / 2
            color: Theme.white
            border.color: root.accentColor
            border.width: 2
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -8
            enabled: root.active
            cursorShape: Qt.PointingHandCursor
            function emitAt(mx) {
                const v = Math.max(0, Math.min(1, mx / Math.max(1, track.width)))
                root.moved(v)
            }
            onPressed: (ev) => emitAt(ev.x - 8)
            onPositionChanged: (ev) => { if (pressed) emitAt(ev.x - 8) }
            onWheel: (ev) => {
                if (!root.wheelEnabled) return
                const step = ev.angleDelta.y > 0 ? 0.05 : -0.05
                root.moved(Math.max(0, Math.min(1, root.clamped + step)))
            }
        }
    }
}
