import QtQuick
import qs.theme
import qs.components
import qs.services

Column {
    id: root
    required property var host
    spacing: 10

    Row {
        spacing: 10
        ManiaButton {
            text: "ENABLE"
            accent: true
            enabled: !!root.host.selectedStartup && !root.host.selectedStartup.enabled
            opacity: enabled ? 1 : 0.45
            fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2
            onClicked: TaskMgr.setStartupEnabled(root.host.selectedStartup, true)
        }
        ManiaButton {
            text: "DISABLE"
            danger: true
            enabled: !!root.host.selectedStartup && root.host.selectedStartup.enabled
            opacity: enabled ? 1 : 0.45
            fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2
            onClicked: TaskMgr.setStartupEnabled(root.host.selectedStartup, false)
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.host.selectedStartup ? ("Selected: " + root.host.selectedStartup.name) : "Select a startup app or click its status pill"
            color: Theme.textOnCanvas; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
        }
    }

    Rectangle {
        width: parent.width; height: parent.height - 46; color: Theme.ink; border.color: Theme.ink; border.width: 3
        Rectangle {
            id: stHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
            Row {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                Text { width: parent.width * 0.28; anchors.verticalCenter: parent.verticalCenter; text: "Name"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                Text { width: parent.width * 0.12; anchors.verticalCenter: parent.verticalCenter; text: "Source"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                Text { width: parent.width * 0.18; anchors.verticalCenter: parent.verticalCenter; text: "Status"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                Text { width: parent.width * 0.42; anchors.verticalCenter: parent.verticalCenter; text: "Command"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
            }
        }
        ManiaScrollBar { flick: startList }
        ListView {
            id: startList
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: stHdr.bottom; anchors.bottom: parent.bottom; clip: true
            model: root.host.filteredStartup
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: stRow
                required property var modelData; required property int index
                readonly property bool sel: !!root.host.selectedStartup && root.host.selectedStartup.file === modelData.file
                width: ListView.view.width; height: 32; color: sel ? Theme.blue : (index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt)

                MouseArea {
                    anchors.fill: parent; z: 0; cursorShape: Qt.PointingHandCursor
                    onClicked: root.host.selectedStartup = stRow.modelData
                }
                Row {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; z: 1
                    Text { width: parent.width * 0.28; anchors.verticalCenter: parent.verticalCenter; text: stRow.modelData.name; elide: Text.ElideRight; color: stRow.sel ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                    Text { width: parent.width * 0.12; anchors.verticalCenter: parent.verticalCenter; text: stRow.modelData.source; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                    Item {
                        width: parent.width * 0.18; height: 32
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 76; height: 22; radius: 4
                            color: stRow.modelData.enabled ? Theme.green : Theme.red
                            border.color: Theme.ink; border.width: 1.5
                            Text { anchors.centerIn: parent; text: stRow.modelData.enabled ? "Enabled" : "Disabled"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.host.selectedStartup = stRow.modelData
                                    TaskMgr.setStartupEnabled(stRow.modelData, !stRow.modelData.enabled)
                                }
                            }
                        }
                    }
                    Text { width: parent.width * 0.42; anchors.verticalCenter: parent.verticalCenter; text: stRow.modelData.cmd; elide: Text.ElideRight; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                }
            }
        }
    }
}
