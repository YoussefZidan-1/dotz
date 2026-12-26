import QtQuick
import qs.theme
import qs.services

// Reference drop-in schema-driven widget plugin for dotz.
// Every single control in the Inspector is auto-generated from manifest.json `schema`!
Item {
    id: root

    property var widget: ({})
    property real uiScale: 1.0
    property bool previewMode: false

    readonly property string metric: (widget && widget.metric) ? String(widget.metric) : "both"
    readonly property bool showLabel: !widget || widget.showLabel !== false
    readonly property string labelText: (widget && widget.labelText) ? String(widget.labelText) : "DOTZ SYSTEM"
    readonly property bool showBar: !widget || widget.showBar !== false
    readonly property real barH: (widget && Number(widget.barHeight) > 0 ? Number(widget.barHeight) : 8) * uiScale
    readonly property color accent: (widget && widget.accentColor) ? widget.accentColor : Theme.cyan
    readonly property real cpuVal: Math.max(0, Math.min(1, Number(SysStats.cpu || 0) / 100))
    readonly property real memVal: Math.max(0, Math.min(1, Number(SysStats.mem || 0) / 100))

    implicitWidth: Math.round(256 * uiScale)
    implicitHeight: Math.round((col.implicitHeight + 24) * 1.0)
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        radius: Math.round(10 * root.uiScale)
        color: Qt.alpha(Theme.surfaceDeep, 0.86)
        border.color: root.accent
        border.width: 2

        Column {
            id: col
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Math.round(14 * root.uiScale)
            spacing: Math.round(8 * root.uiScale)

            Text {
                visible: root.showLabel
                text: root.labelText
                color: root.accent
                font.family: Theme.uiMonoFamily
                font.pixelSize: Math.max(9, Math.round(11 * root.uiScale))
                font.bold: true
                font.letterSpacing: 1.2
                elide: Text.ElideRight
                width: parent.width
            }

            Column {
                visible: root.metric === "cpu" || root.metric === "both"
                width: parent.width; spacing: 3
                Item {
                    width: parent.width; height: Math.round(14 * root.uiScale)
                    Text { anchors.left: parent.left; text: "CPU"; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: Math.max(9, Math.round(10 * root.uiScale)); font.bold: true }
                    Text { anchors.right: parent.right; text: Math.round(root.cpuVal * 100) + "%"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: Math.max(9, Math.round(10 * root.uiScale)); font.bold: true }
                }
                Rectangle {
                    visible: root.showBar
                    width: parent.width; height: root.barH; radius: root.barH / 2
                    color: Qt.alpha(Theme.track, 0.9)
                    Rectangle { height: parent.height; radius: parent.radius; width: parent.width * root.cpuVal; color: root.accent }
                }
            }

            Column {
                visible: root.metric === "ram" || root.metric === "both"
                width: parent.width; spacing: 3
                Item {
                    width: parent.width; height: Math.round(14 * root.uiScale)
                    Text { anchors.left: parent.left; text: "RAM"; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: Math.max(9, Math.round(10 * root.uiScale)); font.bold: true }
                    Text { anchors.right: parent.right; text: Math.round(root.memVal * 100) + "%"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: Math.max(9, Math.round(10 * root.uiScale)); font.bold: true }
                }
                Rectangle {
                    visible: root.showBar
                    width: parent.width; height: root.barH; radius: root.barH / 2
                    color: Qt.alpha(Theme.track, 0.9)
                    Rectangle { height: parent.height; radius: parent.radius; width: parent.width * root.memVal; color: Theme.gold }
                }
            }
        }
    }
}
