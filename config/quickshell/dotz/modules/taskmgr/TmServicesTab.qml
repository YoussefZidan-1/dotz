import QtQuick
import qs.theme
import qs.components
import qs.services

Column {
    id: root
    required property var host
    spacing: 10

    Flow {
        width: parent.width; spacing: 8
        ManiaButton { text: "START"; accent: true; enabled: root.host.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(root.host.selectedUnit, "start", root.host.selectedUnitScope) }
        ManiaButton { text: "STOP"; danger: true; enabled: root.host.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(root.host.selectedUnit, "stop", root.host.selectedUnitScope) }
        ManiaButton { text: "RESTART"; quiet: true; enabled: root.host.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(root.host.selectedUnit, "restart", root.host.selectedUnitScope) }
        ManiaButton { text: "ENABLE"; accent: true; enabled: root.host.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(root.host.selectedUnit, "enable", root.host.selectedUnitScope) }
        ManiaButton { text: "DISABLE"; danger: true; enabled: root.host.selectedUnit !== ""; opacity: enabled ? 1 : 0.45; fontSize: 11; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: TaskMgr.serviceAction(root.host.selectedUnit, "disable", root.host.selectedUnitScope) }
    }
    Rectangle {
        width: parent.width; height: parent.height - 46; color: Theme.ink; border.color: Theme.ink; border.width: 3
        Rectangle {
            id: sHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
            Row {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                Text { width: parent.width * 0.26; anchors.verticalCenter: parent.verticalCenter; text: "Name"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: "Status"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: "Startup"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                Text { width: parent.width * 0.48; anchors.verticalCenter: parent.verticalCenter; text: "Description"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
            }
        }
        ManiaScrollBar { flick: svcList }
        ListView {
            id: svcList
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: sHdr.bottom; anchors.bottom: parent.bottom; clip: true
            model: root.host.filteredServices
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: sRow
                required property var modelData; required property int index
                readonly property bool sel: root.host.selectedUnit === modelData.unit
                width: ListView.view.width; height: 28; color: sel ? Theme.blue : (index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt)
                Row {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    Text { width: parent.width * 0.26; anchors.verticalCenter: parent.verticalCenter; text: sRow.modelData.name; elide: Text.ElideRight; color: sRow.sel ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                    Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: sRow.modelData.status; color: sRow.modelData.status === "Running" ? Theme.green : Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: sRow.modelData.status === "Running" }
                    Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: sRow.modelData.startup || "Static"; color: sRow.modelData.startup === "Enabled" ? Theme.cyan : (sRow.modelData.startup === "Disabled" ? Theme.red : Theme.muted); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: sRow.modelData.startup === "Enabled" }
                    Text { width: parent.width * 0.48; anchors.verticalCenter: parent.verticalCenter; text: sRow.modelData.desc; elide: Text.ElideRight; color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.host.selectedUnit = sRow.modelData.unit
                        root.host.selectedUnitScope = sRow.modelData.scope || "system"
                    }
                }
            }
        }
    }
}
