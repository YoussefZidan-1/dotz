import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components
import "components"

// Complete alternate Minecraft Classic QML Desktop Shell!
// Completely different layout & placement from Sonic Mania:
//   - Bottom-centered 9-slot indented Hotbar (Workspaces 1..9 with white selection frame!)
//   - Classic green Minecraft XP bar above the hotbar (Battery or free RAM % + green level!)
//   - Left Inventory/Crafting & Settings slots; Right Audio, Options & Clock plate
//   - Opens authentic Bedrock-style Options drawer (McToggle + McSlider!) right above hotbar
Item {
    id: root
    property bool controlOpen: false

    Variants {
        model: Quickshell.screens
        delegate: Component {
            PanelWindow {
                id: hudWin
                required property ShellScreen modelData
                screen: modelData
                anchors { bottom: true; left: true; right: true }
                implicitHeight: 92
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "dotz-minecraft-hotbar"
                mask: Region { item: hotbarWrap }

                readonly property int activeWsId: {
                    const m = Hyprland.focusedMonitor
                    if (m && m.activeWorkspace) return m.activeWorkspace.id
                    return 1
                }
                readonly property real xpFraction: {
                    const bat = UPower.displayDevice
                    if (bat && bat.isPresent && bat.percentage >= 0) return Math.max(0, Math.min(1, bat.percentage))
                    return Math.max(0, Math.min(1, 1.0 - (SysStats.memPct || 0)))
                }
                readonly property int xpLevel: Math.round(xpFraction * 100)

                // Check if workspace id exists & has windows
                function hasWindows(wsId) {
                    const list = Hyprland.workspaces ? Hyprland.workspaces.values : []
                    for (let i = 0; i < list.length; i++) {
                        if (list[i].id === wsId) return true
                    }
                    return false
                }

                Column {
                    id: hotbarWrap
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4

                    // Classic Minecraft green XP level bar + floating level number!
                    Item {
                        width: 446
                        height: 16
                        anchors.horizontalCenter: parent.horizontalCenter

                        // Track
                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 8
                            color: "#222222"
                            border.color: "#000000"
                            border.width: 2

                            // Filled XP green bar
                            Rectangle {
                                x: 2; y: 2
                                height: parent.height - 4
                                width: Math.max(0, (parent.width - 4) * hudWin.xpFraction)
                                color: "#80FF20"
                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    height: 2; color: "#3C8527"
                                }
                            }

                            // Classic XP tick dividers
                            Row {
                                anchors.fill: parent; anchors.margins: 2
                                Repeater {
                                    model: 17
                                    Item {
                                        width: (parent.width) / 17; height: parent.height
                                        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Qt.rgba(0, 0, 0, 0.35) }
                                    }
                                }
                            }
                        }

                        // Floating outlined XP green number (#80FF20)
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                            text: String(hudWin.xpLevel)
                            color: "#000000"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                            anchors.horizontalCenterOffset: 1
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                            text: String(hudWin.xpLevel)
                            color: "#80FF20"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                        }
                    }

                    // Main Stone Hotbar Strip (Apps | 9 Workspace Slots | Audio | Options | Alerts | Clock)
                    McPanel {
                        id: barPanel
                        width: barRow.implicitWidth + 24
                        height: 58
                        pad: 4
                        anchors.horizontalCenter: parent.horizontalCenter

                        Row {
                            id: barRow
                            anchors.centerIn: parent
                            spacing: 4

                            // Apps / Launcher slot
                            McSlot {
                                width: 42; height: 42
                                onClicked: ShellState.togglePanel("launcher")
                                PixelIcon { anchors.centerIn: parent; kind: "star"; size: 22 }
                            }

                            // Settings slot
                            McSlot {
                                width: 42; height: 42
                                onClicked: ShellState.openSettings("plugins")
                                PixelIcon { anchors.centerIn: parent; kind: "gear"; size: 22 }
                            }

                            Rectangle { width: 2; height: 34; color: "#555555"; anchors.verticalCenter: parent.verticalCenter }

                            // 9 Authentic Workspace Item Slots with iconic white selection frame!
                            Repeater {
                                model: 9
                                McSlot {
                                    id: wsSlot
                                    required property int index
                                    readonly property int wsId: index + 1
                                    width: 42; height: 42
                                    selected: hudWin.activeWsId === wsId
                                    onClicked: Compositor.focusWorkspace(wsId)

                                    Text {
                                        anchors.centerIn: parent
                                        text: String(wsSlot.wsId)
                                        color: wsSlot.selected ? "#FFFFFF" : (hudWin.hasWindows(wsSlot.wsId) ? "#3F3F3F" : "#666666")
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: wsSlot.selected ? 16 : 13
                                        font.bold: true
                                    }
                                    Rectangle {
                                        visible: hudWin.hasWindows(wsSlot.wsId) && !wsSlot.selected
                                        anchors.right: parent.right; anchors.bottom: parent.bottom
                                        width: 6; height: 6
                                        color: "#80FF20"; border.color: "#1E1E1E"; border.width: 1
                                    }
                                }
                            }

                            Rectangle { width: 2; height: 34; color: "#555555"; anchors.verticalCenter: parent.verticalCenter }

                            // Audio slot
                            McSlot {
                                width: 42; height: 42
                                onClicked: Audio.toggleMute()
                                PixelIcon { anchors.centerIn: parent; kind: Audio.muted ? "muted" : "speaker"; size: 22; level: Audio.volume }
                            }

                            // Minecraft Options / Control Center slot
                            McSlot {
                                width: 42; height: 42
                                selected: root.controlOpen
                                onClicked: root.controlOpen = !root.controlOpen
                                PixelIcon { anchors.centerIn: parent; kind: "control"; size: 22 }
                            }

                            // Alerts slot
                            McSlot {
                                width: 42; height: 42
                                onClicked: ShellState.togglePanel("notifications")
                                PixelIcon { anchors.centerIn: parent; kind: "bell"; size: 22 }
                                Rectangle {
                                    visible: Notifs.unreadCount > 0
                                    anchors.right: parent.right; anchors.top: parent.top
                                    width: 12; height: 12; color: "#CC2B2B"; border.color: "#1E1E1E"; border.width: 1
                                    Text { anchors.centerIn: parent; text: Notifs.unreadCount > 9 ? "+" : String(Notifs.unreadCount); color: "#FFFFFF"; font.pixelSize: 8; font.bold: true }
                                }
                            }

                            // Inset #404040 pixel Clock & Date plate
                            Rectangle {
                                width: 76; height: 42
                                color: "#404040"; border.color: "#1E1E1E"; border.width: 2
                                Column {
                                    anchors.centerIn: parent; spacing: 1
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: Time.hh + ":" + Time.mm; color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true }
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(Time.now, "MMM d").toUpperCase(); color: "#80FF20"; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Authentic Bedrock-style Options / Control Center Drawer above the Hotbar!
    LazyLoader {
        active: root.controlOpen
        McControlDrawer {
            onCloseRequested: root.controlOpen = false
        }
    }
}
