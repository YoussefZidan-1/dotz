import QtQuick
import qs.theme
import qs.components
import qs.services

// Floating KDE Plasma 6 style Edit Mode top toolbar extracted from DepthWallpaper.qml.
Slant {
    id: root
    required property real hostWidth

    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
    width: Math.min(root.hostWidth - 28, topRow.implicitWidth + 46)
    height: 50
    slant: 12
    fill: Qt.alpha(Theme.ink, 0.96)
    borderColor: Theme.gold
    borderWidth: 2.5
    shadowVisible: true
    shadowColor: Theme.crimson
    shadowX: 5; shadowY: 5

    Row {
        id: topRow
        anchors.centerIn: parent
        spacing: 8

        ManiaHeader {
            visible: root.hostWidth > 1120
            anchors.verticalCenter: parent.verticalCenter
            text: "EDIT MODE"
            fontSize: 15
            ribbonHeight: 26
            pointSize: 11
            sidePadding: 14
            minRibbonWidth: 118
            maxRibbonWidth: 160
        }

        ManiaButton {
            anchors.verticalCenter: parent.verticalCenter
            text: "ADD WIDGET"
            iconKind: "star"
            accent: Depth.widgetMenuOpen
            fontSize: 11; barHeight: 28; popRoom: 6; minWidth: 128; slant: 6; shadowSize: 2
            onClicked: {
                Depth.inspectorOpen = false
                Depth.widgetMenuOpen = !Depth.widgetMenuOpen
            }
        }

        ManiaButton {
            anchors.verticalCenter: parent.verticalCenter
            text: "STYLE"
            iconKind: "gear"
            accent: Depth.inspectorOpen
            fontSize: 11; barHeight: 28; popRoom: 6; minWidth: 92; slant: 6; shadowSize: 2
            onClicked: {
                if (Depth.inspectorOpen) Depth.closeInspector()
                else Depth.openInspector(Depth.selectedWidgetId)
            }
        }

        ManiaButton {
            anchors.verticalCenter: parent.verticalCenter
            text: "AUTO"
            iconKind: "ring"
            fontSize: 11; barHeight: 28; popRoom: 6; minWidth: 84; slant: 6; shadowSize: 2
            onClicked: Depth.autoPlaceSelected()
        }

        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 2; height: 24; color: Theme.gridLine }

        ManiaButton {
            anchors.verticalCenter: parent.verticalCenter
            text: "UNDO"
            enabled: Depth.canUndo
            quiet: true
            fontSize: 10; barHeight: 26; popRoom: 6; minWidth: 66; slant: 6; shadowSize: 1
            onClicked: Depth.undo()
        }

        ManiaButton {
            anchors.verticalCenter: parent.verticalCenter
            text: "REDO"
            enabled: Depth.canRedo
            quiet: true
            fontSize: 10; barHeight: 26; popRoom: 6; minWidth: 66; slant: 6; shadowSize: 1
            onClicked: Depth.redo()
        }

        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 2; height: 24; color: Theme.gridLine }

        ManiaButton {
            anchors.verticalCenter: parent.verticalCenter
            text: "RESET"
            quiet: true
            fontSize: 10; barHeight: 26; popRoom: 6; minWidth: 64; slant: 6; shadowSize: 1
            onClicked: Depth.resetClock()
        }

        ManiaButton {
            anchors.verticalCenter: parent.verticalCenter
            text: "DONE"
            accent: true
            fontSize: 12; barHeight: 28; popRoom: 6; minWidth: 82; slant: 6; shadowSize: 2
            onClicked: Depth.applyEdit()
        }

        ManiaButton {
            anchors.verticalCenter: parent.verticalCenter
            text: "X"
            danger: true
            fontSize: 11; barHeight: 28; popRoom: 6; minWidth: 36; slant: 6; shadowSize: 2
            onClicked: Depth.cancelEdit()
        }
    }
}
