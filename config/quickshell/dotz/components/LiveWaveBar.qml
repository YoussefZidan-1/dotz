import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services

// Slowly animating ragged signal wave + bold LIVE / PAUSED / IDLE badge.
// Used wherever MPRIS timeline info is missing or stuck (e.g. SimpMusic, streams).
// Pure GPU single-PathPolyline Shape (zero nested Shapes, zero Canvas overhead,
// 0% CPU when paused or hidden!).
Item {
    id: root

    property color lineColor: Theme.gold
    property real uiScale: 1.0
    property bool active: true
    property bool showBadge: true
    property bool playing: Media.playing
    property bool hasPlayer: Media.hasPlayer
    property real badgeScale: 1.0

    readonly property real waveH: Math.max(12, height)
    readonly property real period: Math.max(12, Math.round(18 * uiScale))
    readonly property int segCount: Math.max(4, Math.ceil((waveClip.width + period * 2) / period) + 1)
    property real phase: 0

    readonly property var wavePoints: {
        const w = Math.max(16, waveClip.width)
        const cy = waveH / 2
        const amp = Math.max(3, waveH * 0.34)
        const p = root.period
        const n = Math.ceil((w + p * 2) / p) + 1
        const pts = []
        for (let i = 0; i < n; i++) {
            const x0 = i * p
            pts.push(Qt.point(x0, cy))
            pts.push(Qt.point(x0 + p * 0.22, cy - amp * 0.90))
            pts.push(Qt.point(x0 + p * 0.44, cy + amp * 0.65))
            pts.push(Qt.point(x0 + p * 0.66, cy - amp * 0.48))
            pts.push(Qt.point(x0 + p * 0.84, cy + amp * 0.32))
        }
        pts.push(Qt.point(n * p, cy))
        return pts
    }

    implicitHeight: Math.max(16, Math.round(18 * uiScale))

    NumberAnimation on phase {
        from: 0
        to: root.period
        duration: 2100
        loops: Animation.Infinite
        running: root.active && root.playing && root.visible && waveClip.width > 10 && !Config.reducedMotion
    }

    Item {
        id: waveClip
        anchors.left: parent.left
        anchors.right: root.showBadge ? liveBadge.left : parent.right
        anchors.rightMargin: root.showBadge ? Math.round(8 * root.uiScale) : 0
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        clip: true

        // Subtle horizontal baseline rail
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 1.5
            color: Qt.rgba(1, 1, 1, 0.18)
        }

        // Single flat GPU polyline — guaranteed crisp on every Qt 6 driver!
        Shape {
            x: -root.phase
            y: 0
            width: Math.max(16, waveClip.width + root.period * 2)
            height: root.waveH

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.hasPlayer ? (root.playing ? root.lineColor : Qt.rgba(1, 1, 1, 0.45)) : Qt.rgba(1, 1, 1, 0.30)
                strokeWidth: Math.max(1.8, 2.2 * root.uiScale)
                joinStyle: ShapePath.MiterJoin
                capStyle: ShapePath.RoundCap
                PathPolyline { path: root.wavePoints }
            }
        }
    }

    // Bold LIVE / PAUSED / IDLE badge with gently pulsing live indicator dot
    Rectangle {
        id: liveBadge
        visible: root.showBadge
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: liveRow.implicitWidth + Math.round(12 * root.uiScale * root.badgeScale)
        height: Math.max(15, Math.round(17 * root.uiScale * root.badgeScale))
        radius: 3
        color: root.hasPlayer ? (root.playing ? Theme.red : Theme.ink) : Theme.ink
        border.color: root.hasPlayer ? (root.playing ? Theme.ink : root.lineColor) : Qt.rgba(1, 1, 1, 0.35)
        border.width: 1.5

        Row {
            id: liveRow
            anchors.centerIn: parent
            spacing: Math.round(4 * root.uiScale * root.badgeScale)

            Rectangle {
                visible: root.hasPlayer
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(5, Math.round(6 * root.uiScale * root.badgeScale))
                height: width
                radius: width / 2
                color: root.playing ? Theme.gold : Qt.rgba(1, 1, 1, 0.50)
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: root.active && root.hasPlayer && root.playing && root.visible && !Config.reducedMotion
                    NumberAnimation { to: 0.25; duration: 680; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 680; easing.type: Easing.InOutSine }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.hasPlayer ? (root.playing ? "LIVE" : "PAUSED") : "IDLE"
                color: root.hasPlayer && root.playing ? Theme.white : root.lineColor
                font.family: Theme.monoFamily
                font.pixelSize: Math.max(10, Math.round(10 * root.uiScale * root.badgeScale))
                font.bold: true
                textFormat: Text.PlainText
            }
        }
    }
}
