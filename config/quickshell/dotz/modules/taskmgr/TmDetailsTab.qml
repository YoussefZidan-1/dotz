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
    ListModel { id: detModel }

    function syncDetModel() {
        const src = root.host.filteredProcs || []
        const n = src.length
        for (let i = 0; i < n; i++) {
            const p = src[i]
            const obj = {
                pid: p.pid,
                name: String(p.name || ""),
                user: String(p.user || ""),
                status: String(p.status || ""),
                cpu: Number(p.cpu) || 0,
                memMb: Number(p.memMb) || 0,
                cmd: String(p.cmd || ""),
                iconUrl: root.host.resolveProcIcon(p.name, p.cmd)
            }
            if (i < detModel.count) detModel.set(i, obj)
            else detModel.append(obj)
        }
        if (detModel.count > n) detModel.remove(n, detModel.count - n)
    }

    Component.onCompleted: root.syncDetModel()
    Connections {
        target: root.host
        function onFilteredProcsChanged() { root.syncDetModel() }
    }

    ManiaScrollBar { flick: detList }
    ListView {
        id: detList
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: dHdr.bottom; anchors.bottom: parent.bottom; clip: true
        model: detModel
        boundsBehavior: Flickable.StopAtBounds
        delegate: Rectangle {
            id: dRow
            required property int index
            required property int pid
            required property string name
            required property string user
            required property string status
            required property real cpu
            required property real memMb
            required property string cmd
            required property string iconUrl
            readonly property bool sel: root.host.selectedPid === pid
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
