import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import "components"

// Authentic Minecraft Creative Inventory App Launcher!
// Indented #8B8B8B item slots filled with real DesktopEntries icons,
// #000000 classic search input, and #100010 purple hover tooltip.
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-launcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property string query: ""
    property int selIdx: 0
    property bool showTip: PluginManager.getSetting("minecraft", "showTooltips", true)

    readonly property var apps: {
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : []
        const q = win.query.trim().toLowerCase()
        const out = []
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            if (!a || a.noDisplay) continue
            const nm = String(a.name || "")
            if (!q || nm.toLowerCase().indexOf(q) !== -1) out.push(a)
        }
        out.sort((a, b) => String(a.name || "").localeCompare(String(b.name || "")))
        return out
    }

    function launchAt(idx) {
        if (idx < 0 || idx >= win.apps.length) return
        const app = win.apps[idx]
        if (app && app.execute) app.execute()
        ShellState.closePanel()
    }

    onQueryChanged: selIdx = 0
    Component.onCompleted: searchInput.forceActiveFocus()

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.56
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    McPanel {
        id: invPanel
        width: 536
        height: 446
        anchors.centerIn: parent
        pad: 12

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            spacing: 10

            // Header + classic black search input
            Item {
                width: parent.width; height: 28
                Text {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: "Creative Inventory"
                    color: "#3F3F3F"; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                }
                Rectangle {
                    width: 240; height: 26
                    anchors.right: closeBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    color: "#000000"; border.color: "#A0A0A0"; border.width: 2
                    TextInput {
                        id: searchInput
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 12
                        onTextChanged: win.query = text
                        Keys.onPressed: (ev) => {
                            const cols = 9
                            if (ev.key === Qt.Key_Escape) { ShellState.closePanel(); ev.accepted = true }
                            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { win.launchAt(win.selIdx); ev.accepted = true }
                            else if (ev.key === Qt.Key_Right && win.selIdx + 1 < win.apps.length) { win.selIdx++; appGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                            else if (ev.key === Qt.Key_Left && win.selIdx > 0) { win.selIdx--; appGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                            else if (ev.key === Qt.Key_Down && win.selIdx + cols < win.apps.length) { win.selIdx += cols; appGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                            else if (ev.key === Qt.Key_Up && win.selIdx - cols >= 0) { win.selIdx -= cols; appGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                        }
                        Text {
                            visible: searchInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search items..."
                            color: "#777777"; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                        }
                    }
                }
                McButton {
                    id: closeBtn
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: "×"; minWidth: 26; barHeight: 24; fontSize: 12
                    onClicked: ShellState.closePanel()
                }
            }

            // 9-column indented app slot grid!
            GridView {
                id: appGrid
                width: parent.width
                height: parent.height - 76
                clip: true
                cellWidth: Math.floor(width / 9)
                cellHeight: 54
                model: win.apps
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    width: appGrid.cellWidth
                    height: appGrid.cellHeight

                    McSlot {
                        anchors.centerIn: parent
                        width: 48; height: 48
                        selected: cell.index === win.selIdx
                        onClicked: win.launchAt(cell.index)

                        IconImage {
                            anchors.centerIn: parent
                            source: cell.modelData.icon ? Quickshell.iconPath(cell.modelData.icon, "application-x-executable") : ""
                            implicitSize: 30
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                            onEntered: win.selIdx = cell.index
                        }
                    }
                }
            }

            // Bottom purple tooltip preview bar (shows currently selected app!)
            Item {
                width: parent.width; height: 28
                McTooltip {
                    visible: win.showTip && win.apps.length > 0 && win.selIdx < win.apps.length
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: (win.apps[win.selIdx] && win.apps[win.selIdx].name) ? win.apps[win.selIdx].name : ""
                    subText: "Click or press Enter to launch"
                }
                Text {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: win.apps.length + " items"
                    color: "#555555"; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                }
            }
        }
    }
}
