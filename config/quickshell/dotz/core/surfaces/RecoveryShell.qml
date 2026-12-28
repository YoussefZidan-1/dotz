import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.kit

// Minimal built-in Safe Mode / Recovery Shell.
// Mounted ONLY when plugins/ui/ is empty, the active UI plugin fails to load,
// or startup crashes twice (boot-guard.json). Zero dependency on any UI plugin!
PanelWindow {
    id: win

    property string errorText: ""

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: Qt.alpha(Theme.scrim, 0.72)
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "dotz-recovery"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    DotzPanel {
        anchors.centerIn: parent
        width: Math.min(560, Math.max(360, win.width - 48))
        height: Math.min(win.height - 64, col.implicitHeight + 40)
        padding: 20

        Column {
            id: col
            width: parent.width
            spacing: 14

            Row {
                spacing: 10
                DotzBadge {
                    text: "SAFE MODE"
                    tone: "warning"
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "dotz Recovery Shell"
                    color: Theme.uiText
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 18
                    font.bold: true
                    textFormat: Text.PlainText
                }
            }

            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: win.errorText.length > 0
                    ? win.errorText
                    : "The active UI plugin could not be loaded. Pick another installed plugin below or open Settings / a terminal."
                color: Theme.uiTextSub
                font.family: Theme.uiMonoFamily
                font.pixelSize: 12
                textFormat: Text.PlainText
            }

            DotzCard {
                width: parent.width
                padding: 12

                Column {
                    width: parent.width
                    spacing: 8

                    Text {
                        text: "INSTALLED UI PLUGINS (" + PluginManager.uiPlugins.length + ")"
                        color: Theme.uiTextSub
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                        font.bold: true
                    }

                    Text {
                        visible: PluginManager.uiPlugins.length === 0
                        text: "No UI plugins found under plugins/ui/ or ~/.config/dotz/plugins/ui/."
                        color: Theme.uiTextDim
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }

                    Flow {
                        visible: PluginManager.uiPlugins.length > 0
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: PluginManager.uiPlugins
                            DotzButton {
                                required property var modelData
                                text: String(modelData.name || modelData.id)
                                variant: modelData.id === PluginManager.activeUiId ? "primary" : "default"
                                compact: true
                                enabled: String(modelData.entry || "").length > 0
                                onClicked: PluginManager.recoverWithPlugin(modelData.id)
                            }
                        }
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: 8
                DotzButton {
                    text: "Open Settings"
                    variant: "primary"
                    iconKind: "settings"
                    compact: true
                    onClicked: ShellState.openSettings("desktop_bar")
                }
                DotzButton {
                    text: "Open Terminal"
                    iconKind: "control"
                    compact: true
                    onClicked: Quickshell.execDetached(["sh", "-c", "for t in kitty foot alacritty wezterm xterm; do command -v \"$t\" >/dev/null 2>&1 && exec \"$t\"; done"])
                }
                DotzButton {
                    text: "Rescan Plugins"
                    iconKind: "reboot"
                    compact: true
                    onClicked: PluginManager.refresh()
                }
            }
        }
    }
}
