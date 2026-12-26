import QtQuick
import qs.theme
import qs.components
import qs.services

Rectangle {
    color: Theme.ink; border.color: Theme.ink; border.width: 3
    Rectangle {
        id: uHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
        Row {
            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
            Text { width: parent.width * 0.36; anchors.verticalCenter: parent.verticalCenter; text: "User"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
            Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: "Processes"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
            Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: "CPU"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
            Text { width: parent.width * 0.24; anchors.verticalCenter: parent.verticalCenter; text: "Memory"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
        }
    }
    ManiaScrollBar { flick: usersList }
    ListView {
        id: usersList
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: uHdr.bottom; anchors.bottom: parent.bottom; clip: true
        model: TaskMgr.users
        delegate: Rectangle {
            required property var modelData; required property int index
            width: ListView.view.width; height: 32; color: index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt
            Row {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                Text { width: parent.width * 0.36; anchors.verticalCenter: parent.verticalCenter; text: TaskMgr.showFullAccount ? (modelData.user + " (local)") : modelData.user; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true }
                Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: String(modelData.procs); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: modelData.cpu.toFixed(1) + "%"; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
                Text { width: parent.width * 0.24; anchors.verticalCenter: parent.verticalCenter; text: TaskMgr.formatMem(modelData.memMb); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12 }
            }
        }
    }
}
