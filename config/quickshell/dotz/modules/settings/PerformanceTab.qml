import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import "../../utils/settingsRegistry.js" as SettingsRegistry

// Performance presets, motion controls, collapsed advanced timings, and safe reset.
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    property bool timingsOpen: false
    property bool lowVramOn: false
    property bool lowVramDirty: false
    readonly property string lowVramFlagPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/dotz/low-vram"
    readonly property var presets: SettingsRegistry.perfPresets()
    readonly property bool ambientRingsOn: !!Config.get("motion.ambientRings", true)

    Process {
        id: lowVramCheck
        command: ["test", "-f", tabRoot.lowVramFlagPath]
        onExited: (code) => { tabRoot.lowVramOn = (code === 0) }
    }

    Component.onCompleted: {
        lowVramCheck.running = true
        syncExpandedFromHost()
    }

    function syncExpandedFromHost() {
        if (tabRoot.host.highlightRowId === "perf_timings" || tabRoot.host.expandAdvanced)
            tabRoot.timingsOpen = true
    }

    function setLowVram(enable) {
        tabRoot.lowVramOn = enable
        tabRoot.lowVramDirty = true
        if (enable) {
            Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && : > \"$1\"", "sh", tabRoot.lowVramFlagPath])
        } else {
            Quickshell.execDetached(["rm", "-f", tabRoot.lowVramFlagPath])
        }
        tabRoot.host.flashSaved()
    }

    function applyEcoProfile() {
        Config.setValues({
            "motion.reduced": true,
            "motion.ambientRings": false,
            "stats.intervalMs": 4000,
            "motion.overlayUnloadHoldMs": 180,
            "motion.idleGcDelayMs": 1000,
            "clipboard.maxEntries": 100,
            "clipboard.linkPreviews": false,
            "clipboard.autoOcr": false
        })
        if (Depth.enabled) {
            Depth.enabled = false
            Depth.persist()
        }
        if (Time.showSec) Time.toggleSec()
        tabRoot.host.flashSaved()
    }

    function isPresetActive(p) {
        if (!p || !p.values) return false
        const v = p.values
        return Config.statsIntervalMs === v["stats.intervalMs"]
            && Config.reducedMotion === v["motion.reduced"]
            && tabRoot.ambientRingsOn === v["motion.ambientRings"]
            && Config.overlayUnloadHoldMs === v["motion.overlayUnloadHoldMs"]
            && Config.idleGcDelayMs === v["motion.idleGcDelayMs"]
    }

    Connections {
        target: tabRoot.host
        function onHighlightRowIdChanged() { tabRoot.syncExpandedFromHost() }
    }

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: pfCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: pfCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "Performance"
                subtitle: "Balance smooth animations, battery life, and memory cleanup."
            }

            // 1) PERFORMANCE MODE PRESETS
            SettingCard {
                title: "PERFORMANCE MODE PRESETS"
                subtitle: "Apply a balanced bundle of polling, animation, and memory settings in one click."
                titleColor: Theme.gold
                rowId: "perf_presets"
                highlighted: tabRoot.host.highlightRowId === "perf_presets"

                Flow {
                    id: presetFlow
                    width: parent.width
                    spacing: 10
                    readonly property int cols: tabRoot.width < 580 ? 1 : 3
                    readonly property int pW: Math.floor((width - (cols - 1) * 10) / cols)

                    Repeater {
                        model: tabRoot.presets
                        Rectangle {
                            id: pCard
                            required property var modelData
                            readonly property bool active: tabRoot.isPresetActive(modelData)
                            width: presetFlow.pW
                            height: Math.max(82, pColInner.implicitHeight + 24)
                            radius: Theme.chromeIsSlanted ? 0 : 7
                            color: pCard.active ? Qt.alpha(Theme.blue, 0.34) : Theme.surfaceDeep
                            border.color: pCard.active ? Theme.gold : (pmM.containsMouse ? Theme.cyan : Theme.gridLine)
                            border.width: pCard.active ? 2 : 1.5

                            Column {
                                id: pColInner
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12; spacing: 4
                                Row {
                                    width: parent.width; spacing: 6
                                    Text {
                                        text: pCard.modelData.label
                                        color: pCard.active ? Theme.gold : Theme.uiText
                                        font.family: Theme.displayFamily; font.pixelSize: 13; font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                    Rectangle {
                                        visible: pCard.active
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: actLbl.implicitWidth + 10; height: 16
                                        radius: Theme.chromeIsSlanted ? 0 : 8
                                        color: Theme.gold
                                        Text {
                                            id: actLbl; anchors.centerIn: parent
                                            text: "ACTIVE"
                                            color: Theme.ink; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                                        }
                                    }
                                }
                                Text {
                                    width: parent.width; wrapMode: Text.Wrap
                                    text: pCard.modelData.desc
                                    color: Theme.uiTextSub
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                    textFormat: Text.PlainText
                                }
                            }
                            MouseArea {
                                id: pmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Config.setValues(pCard.modelData.values)
                                    tabRoot.host.flashSaved()
                                }
                            }
                        }
                    }
                }
            }

            // 2) LOW-END & LOW-VRAM MODES (with honest trade-offs)
            SettingCard {
                title: "LOW-END & LOW-VRAM OPTIONS"
                subtitle: "Extra savings for older laptops, 4 GB RAM, or small integrated GPUs (<= 512 MB VRAM)."
                titleColor: Theme.gold
                rowId: "perf_low_end"
                highlighted: tabRoot.host.highlightRowId === "perf_low_end"

                SettingRow {
                    title: "One-Click Eco Profile (Low RAM / CPU)"
                    desc: "Disables Depth wallpaper, clock seconds (60s rollover), ambient rings, link previews, and auto-OCR; reduces motion; caps clipboard to 100; 4s meter refresh."
                    ConfirmButton {
                        text: "Apply Eco Profile"
                        confirmText: "Confirm Eco Profile"
                        onConfirmed: tabRoot.applyEcoProfile()
                    }
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "Trade-offs: no depth parallax, no live clock seconds, reduced animations, shorter clipboard history (100), and no auto link banners or OCR."
                    color: Theme.gold
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    textFormat: Text.PlainText
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Ultra-Low VRAM Mode (Basic Render Loop)"
                    desc: "Sets QSG_RENDER_LOOP=basic on next start (~49 MB to ~26 MB VRAM, -47%, -2 threads, -2 FDs)."
                    TogglePill {
                        checked: tabRoot.lowVramOn
                        onToggled: tabRoot.setLowVram(!tabRoot.lowVramOn)
                    }
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "Downfalls: +15 MB more Private_Dirty RAM, +14 MB GTT, and possible frame hitching during heavy simultaneous animations (Hub drop, Spotlight spring, Depth Cava). Requires shell restart."
                    color: Theme.gold
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    textFormat: Text.PlainText
                }
                Rectangle {
                    visible: tabRoot.lowVramDirty
                    width: parent.width
                    height: 36
                    radius: Theme.chromeIsSlanted ? 0 : 6
                    color: Qt.alpha(Theme.gold, 0.16)
                    border.color: Theme.gold
                    border.width: 1

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 10
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(80, parent.width - 130)
                            text: "Restart dotz to apply Ultra-Low VRAM Mode."
                            color: Theme.gold
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 112; height: 24
                            radius: Theme.chromeIsSlanted ? 0 : 5
                            color: Theme.blue
                            border.color: Theme.gold; border.width: 1
                            Text { anchors.centerIn: parent; text: "RESTART SHELL"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Quickshell.execDetached(["systemctl", "--user", "restart", "dotz.service"])
                            }
                        }
                    }
                }
            }

            // 3) MOTION & EFFECTS
            SettingCard {
                title: "MOTION & EFFECTS"
                subtitle: "Keep dotz calm and battery-friendly when needed."
                titleColor: Theme.cyan
                rowId: "perf_motion"
                highlighted: tabRoot.host.highlightRowId === "perf_motion"

                SettingRow {
                    title: "Reduce Motion"
                    desc: "Turn off spinning rings, pulsing dots, and heavy transitions across dotz."
                    TogglePill {
                        checked: Config.reducedMotion
                        onToggled: tabRoot.host.setCfg("motion.reduced", !Config.reducedMotion)
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Ambient Rings"
                    desc: "Show gentle rotating background rings inside open panels and dialogs."
                    opacity: Config.reducedMotion ? 0.45 : 1.0
                    enabled: !Config.reducedMotion
                    TogglePill {
                        checked: tabRoot.ambientRingsOn
                        onToggled: tabRoot.host.setCfg("motion.ambientRings", !tabRoot.ambientRingsOn)
                    }
                }
            }

            // 3) ADVANCED TIMINGS (closed by default)
            SettingCard {
                title: "ADVANCED · TIMINGS"
                subtitle: "Fine-tune polling intervals, GPU buffer holds, and garbage collection."
                titleColor: Theme.uiTextSub
                collapsible: true
                expanded: tabRoot.timingsOpen
                onExpandedChanged: tabRoot.timingsOpen = expanded
                rowId: "perf_timings"
                highlighted: tabRoot.host.highlightRowId === "perf_timings"

                SettingRow {
                    title: "System Meter Refresh"
                    desc: "How often CPU and RAM meters sample /proc (higher saves CPU)."
                    Stepper { value: Config.statsIntervalMs; step: 500; minVal: 1000; maxVal: 10000; suffix: " ms"; onStepped: (v) => tabRoot.host.setCfg("stats.intervalMs", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Overlay Memory Hold"
                    desc: "Grace period before releasing closed overlay GPU buffers."
                    Stepper { value: Config.overlayUnloadHoldMs; step: 40; minVal: 120; maxVal: 1200; suffix: " ms"; onStepped: (v) => tabRoot.host.setCfg("motion.overlayUnloadHoldMs", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Idle Cleanup Delay"
                    desc: "Wait time after closing overlays before running JS garbage collection."
                    Stepper { value: Config.idleGcDelayMs; step: 200; minVal: 400; maxVal: 8000; suffix: " ms"; onStepped: (v) => tabRoot.host.setCfg("motion.idleGcDelayMs", Math.round(v)) }
                }
            }

            // 4) RESET
            SettingCard {
                title: "RESET SETTINGS"
                subtitle: "Restore default config values without touching your personal data."
                titleColor: Theme.red

                SettingRow {
                    title: "Reset All dotz Settings"
                    desc: "Clears ~/.config/dotz/config.json. Notes, Alarms, and Clipboard Vault stay safe."
                    rowId: "perf_reset"
                    highlighted: tabRoot.host.highlightRowId === "perf_reset"
                    ConfirmButton {
                        text: "Reset All Settings"
                        confirmText: "Click Again to Reset"
                        onConfirmed: {
                            Config.resetAll()
                            tabRoot.host.flashSaved()
                            Notifs.notifySystem("SETTINGS", "DEFAULTS RESTORED", "All config overrides cleared.", 1)
                        }
                    }
                }
            }
        }
    }
}
