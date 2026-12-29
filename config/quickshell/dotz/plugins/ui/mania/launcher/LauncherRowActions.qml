import QtQuick
import qs.theme
import qs.components
import qs.services

// Right-side row controls for Launcher results (action badge + favorite + lock + delete).
Row {
    id: root
    required property var rowData
    required property bool isClip
    required property bool isLockedMasked
    required property bool elevated
    signal requestPwModal(string kind, int targetId)
    signal requestDelete()

    spacing: 8

    Slant {
        visible: !root.isClip && (root.elevated || root.rowData.kind === "calc")
        width: actTxt.implicitWidth + 16
        height: 20
        slant: 6
        fill: root.rowData.kind === "calc" ? Theme.green : Theme.gold
        borderColor: Theme.ink
        borderWidth: 1.5
        shadowVisible: false

        Text {
            id: actTxt
            anchors.centerIn: parent
            text: (root.rowData.kind === "emoji" || root.rowData.kind === "kaomoji" || root.rowData.kind === "calc")
                ? "COPY"
                : (root.rowData.kind === "cmd" ? "RUN" : "OPEN")
            color: Theme.ink
            font.family: Theme.monoFamily
            font.pixelSize: 10
        }
    }

    Rectangle {
        visible: root.isClip
        width: 28; height: 28; radius: 5
        color: favM.containsMouse ? Theme.gold : (root.rowData.favorite ? Theme.gold : Theme.tagFill)
        border.color: Theme.ink; border.width: 1.5
        scale: favM.containsMouse ? 1.12 : 1.0
        Behavior on scale { SpringAnimation { spring: 6; damping: 0.34 } }

        PixelIcon {
            anchors.centerIn: parent; kind: "star"; size: 18
            color: root.rowData.favorite ? Theme.ink : Theme.muted
            accentColor: root.rowData.favorite ? Theme.goldDeep : Theme.tagFill
        }
        MouseArea {
            id: favM
            anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.rowData.locked) root.requestPwModal("removelock", root.rowData.id)
                else Clipboard.toggleFavorite(root.rowData.id)
            }
        }
    }

    Rectangle {
        visible: root.isClip && !root.rowData.isImage
        width: 28; height: 28; radius: 5
        color: lockM.containsMouse ? Theme.cyan : (root.rowData.locked ? (root.rowData.unlocked ? Theme.green : Theme.red) : Theme.tagFill)
        border.color: Theme.ink; border.width: 1.5
        scale: lockM.containsMouse ? 1.12 : 1.0
        Behavior on scale { SpringAnimation { spring: 6; damping: 0.34 } }

        PixelIcon {
            anchors.centerIn: parent; kind: "lock"; size: 18
            color: root.rowData.locked ? Theme.white : Theme.cyan
            accentColor: root.rowData.locked ? Theme.gold : Theme.blue
        }
        MouseArea {
            id: lockM
            anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (!root.rowData.locked) root.requestPwModal("set", root.rowData.id)
                else if (!root.rowData.unlocked) root.requestPwModal("unlock", root.rowData.id)
                else root.requestPwModal("removelock", root.rowData.id)
            }
        }
    }

    Rectangle {
        visible: root.isClip && !root.isLockedMasked
        width: 26; height: 26; radius: 13
        anchors.verticalCenter: parent.verticalCenter
        color: cDelM.containsMouse ? Theme.gold : Theme.red
        border.color: Theme.ink; border.width: 1.5
        scale: cDelM.containsMouse ? 1.12 : 1.0
        Behavior on scale { SpringAnimation { spring: 6; damping: 0.34 } }

        Text {
            anchors.centerIn: parent; text: "X"; color: Theme.ink
            font.family: Theme.displayFamily; font.pixelSize: 11
        }
        MouseArea {
            id: cDelM
            anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
            onClicked: root.requestDelete()
        }
    }
}
