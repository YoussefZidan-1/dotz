import QtQuick
import qs.theme
import qs.components
import qs.services

// Left-side workspace selector pills with lifting 3D cutout numbers.
Row {
    id: root
    required property var workspaces
    spacing: 10

    Repeater {
        model: root.workspaces
        Item {
            id: wsWrap
            required property var modelData
            readonly property bool isActive: modelData.focused || modelData.active
            readonly property bool isUrgent: modelData.urgent
            readonly property bool elevated: isActive || wsMouse.containsMouse
            readonly property bool isSpecial: Boolean(modelData.isSpecial || String(modelData.name || "").startsWith("special:"))
            readonly property string displayLabel: isSpecial
                ? String(modelData.name || "").replace(/^special:/, "S:").toUpperCase()
                : String(modelData.name || modelData.id)
            width: Math.max(42, Math.min(128, wsNum.implicitWidth + 24))
            height: 46

            Slant {
                id: wsBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                height: 28
                slant: 10
                fill: wsWrap.isUrgent ? Theme.red : (wsWrap.isSpecial ? Theme.blue : Theme.ink)
                borderColor: wsWrap.isSpecial ? Theme.cyan : Theme.ink
                borderWidth: wsWrap.isSpecial ? 1.5 : 0
                shadowVisible: wsWrap.elevated || wsWrap.isUrgent
                shadowColor: wsWrap.isUrgent ? Theme.gold : Theme.crimson
                shadowX: 4
                shadowY: 4
                lift: wsWrap.elevated ? 2.5 : 0
            }

            CutoutText {
                id: wsNum
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: -wsBar.lift
                y: wsWrap.elevated ? (wsBar.y - implicitHeight * 0.62) : (wsBar.y - implicitHeight * 0.40)
                scale: wsWrap.elevated ? 1.12 : 1.0
                transformOrigin: Item.Bottom
                text: wsWrap.displayLabel
                color: wsWrap.elevated ? Theme.gold : Theme.white
                bottomColor: wsWrap.elevated ? Theme.goldDeep : "transparent"
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.5
                shadowX: 1.5
                shadowY: 2.5
                shadowSteps: 2
                font.family: Theme.logoFamily
                font.pixelSize: 24

                Behavior on y { SpringAnimation { spring: 6.2; damping: 0.34 } }
                Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.32 } }
            }

            MouseArea {
                id: wsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ShellState.focusWorkspace(wsWrap.modelData.id)
            }
        }
    }
}
