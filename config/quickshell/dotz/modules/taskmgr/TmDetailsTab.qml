import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

Rectangle {
    id: root
    required property var host
    required property var menuOrigin

    color: Theme.ink; border.color: Theme.ink; border.width: 3
    Rectangle {
        id: dHdr; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 32; color: Theme.blue
        Row {
            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
            Text { width: parent.width * 0.22; anchors.verticalCenter: parent.verticalCenter; text: "Name" + root.host.sortArrow("name"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; MouseArea { anchors.fill: parent; onClicked: root.host.toggleSort("name") } }
            Text { width: parent.width * 0.08; anchors.verticalCenter: parent.verticalCenter; text: "PID" + root.host.sortArrow("pid"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; MouseArea { anchors.fill: parent; onClicked: root.host.toggleSort("pid") } }
            Text { width: parent.width * 0.11; anchors.verticalCenter: parent.verticalCenter; text: "Status"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
            Text { width: parent.width * 0.11; anchors.verticalCenter: parent.verticalCenter; text: "User"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
            Text { width: parent.width * 0.08; anchors.verticalCenter: parent.verticalCenter; text: "CPU" + root.host.sortArrow("cpu"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; MouseArea { anchors.fill: parent; onClicked: root.host.toggleSort("cpu") } }
            Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: "Memory" + root.host.sortArrow("memMb"); color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; MouseArea { anchors.fill: parent; onClicked: root.host.toggleSort("memMb") } }
            Text { width: parent.width * 0.27; anchors.verticalCenter: parent.verticalCenter; text: "Command line"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
        }
    }
    ManiaScrollBar { flick: detList }
    ListView {
        id: detList
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: dHdr.bottom; anchors.bottom: parent.bottom; clip: true
        model: root.host.filteredProcs
        boundsBehavior: Flickable.StopAtBounds
        delegate: Rectangle {
            id: dRow
            required property var modelData
            required property int index
            readonly property int pid: modelData.pid
            readonly property string name: modelData.name
            readonly property string user: modelData.user
            readonly property string status: modelData.status
            readonly property real cpu: modelData.cpu
            readonly property real memMb: modelData.memMb
            readonly property string cmd: modelData.cmd
            readonly property bool sel: root.host.selectedPid === pid
            readonly property string iconUrl: root.host.resolveProcIcon(name, cmd)
            width: ListView.view.width; height: 28; color: sel ? Theme.blue : (index % 2 === 0 ? Theme.surfaceRow : Theme.surfaceRowAlt)
            Row {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                Row {
                    width: parent.width * 0.22; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    IconImage { visible: dRow.iconUrl.length > 0; source: dRow.iconUrl; implicitSize: 16; anchors.verticalCenter: parent.verticalCenter }
                    PixelIcon { visible: dRow.iconUrl.length === 0; kind: dRow.user === "root" ? "ring" : "star"; size: 14; color: dRow.user === "root" ? Theme.cyan : Theme.gold; anchors.verticalCenter: parent.verticalCenter }
                    Text { width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter; text: dRow.name; elide: Text.ElideRight; color: dRow.sel ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                }
                Text { width: parent.width * 0.08; anchors.verticalCenter: parent.verticalCenter; text: String(dRow.pid); color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                Text { width: parent.width * 0.11; anchors.verticalCenter: parent.verticalCenter; text: dRow.status; elide: Text.ElideRight; color: dRow.status === "Running" ? Theme.green : Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                Text { width: parent.width * 0.11; anchors.verticalCenter: parent.verticalCenter; text: dRow.user; elide: Text.ElideRight; color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                Text { width: parent.width * 0.08; anchors.verticalCenter: parent.verticalCenter; text: dRow.cpu.toFixed(1); color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                Text { width: parent.width * 0.13; anchors.verticalCenter: parent.verticalCenter; text: TaskMgr.formatMem(dRow.memMb); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                Text { width: parent.width * 0.27; anchors.verticalCenter: parent.verticalCenter; text: dRow.cmd; elide: Text.ElideRight; color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
            }
            MouseArea {
                anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                onClicked: (m) => {
                    root.host.selectedPid = dRow.pid
                    root.host.selectedProcName = dRow.name
                    root.host.selectedIsGroup = false
                    root.host.selectedPids = [dRow.pid]
                    if (m.button === Qt.RightButton) {
                        const pt = mapToItem(root.menuOrigin, m.x, m.y)
                        root.host.openContextMenu(dRow.pid, [dRow.pid], dRow.name, pt.x, pt.y, "", false)
                    }
                }
            }
        }
    }
}
