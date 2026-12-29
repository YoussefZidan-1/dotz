import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Expressive full-screen Sonic Mania Power Menu overlay:
// Pops directly in the center of the screen with staggered per-tile springs
// (each card moves faster than its colored offset shadow), lifting 3D cutout
// labels, double-tap confirm with countdown bar for destructive actions, and
// responsive symmetric layout on every screen size.
Item {
    id: win
    anchors.fill: parent
    readonly property ShellScreen screen: ShellState.screen ?? Quickshell.screens[0]
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "power"
    property bool entered: false
    property bool keepOpen: false
    property int selected: 0
    property string confirmAction: ""
    property real confirmRemain: 0

    readonly property real screenW: win.width > 0 ? win.width : (win.screen ? win.screen.width : 1280)
    readonly property real screenH: win.height > 0 ? win.height : (win.screen ? win.screen.height : 720)
    readonly property real uiScale: Math.max(0.72, Math.min(1.08, Math.min(screenW / 1180, screenH / 700)))
    readonly property int cols: screenW >= 780 ? 5 : (screenW >= 460 ? 3 : 2)
    readonly property int rows: Math.ceil(actions.length / cols)
    readonly property real gapX: Math.round(22 * uiScale)
    readonly property real gapY: Math.round(26 * uiScale)
    readonly property real maxGridW: Math.max(260, screenW - 56)
    readonly property real tileW: Math.round(Math.max(112, Math.min(162 * uiScale, (maxGridW - gapX * (cols - 1)) / cols)))
    readonly property real tileH: Math.round(Math.max(122, Math.min(168 * uiScale, tileW * 1.06)))
    readonly property real gridW: cols * tileW + (cols - 1) * gapX
    readonly property real gridH: rows * tileH + (rows - 1) * gapY

    readonly property var actions: [
        { id: "lock",    label: "LOCK",      confirmLabel: "LOCK",     icon: "lock",   accent: Theme.cyan,   accentDeep: Theme.cyanDeep,   danger: false },
        { id: "suspend", label: "SUSPEND",   confirmLabel: "SUSPEND",  icon: "moon",   accent: Theme.blue,   accentDeep: Theme.blueDeep,   danger: false },
        { id: "logout",  label: "LOGOUT",    confirmLabel: "SURE?",    icon: "logout", accent: Theme.gold,   accentDeep: Theme.goldDeep,   danger: true  },
        { id: "reboot",  label: "REBOOT",    confirmLabel: "SURE?",    icon: "reboot", accent: Theme.green,  accentDeep: Theme.greenDeep,  danger: true  },
        { id: "power",   label: "POWER OFF", confirmLabel: "CONFIRM!", icon: "power",  accent: Theme.red,    accentDeep: Theme.crimson,    danger: true  }
    ]

    function _runSystemctl(action, label) {
        ShellState.runPowerAction(action, label)
    }

    function trigger(actionObj) {
        if (!actionObj) return
        if (actionObj.danger && win.confirmAction !== actionObj.id) {
            win.confirmAction = actionObj.id
            win.confirmRemain = 1.0
            confirmTick.restart()
            return
        }
        win.confirmAction = ""
        confirmTick.stop()
        const id = actionObj.id
        ShellState.closePanel()
        if (id === "lock")
            ShellState.lockScreen()
        else if (id === "suspend")
            win._runSystemctl("suspend", "SUSPEND")
        else if (id === "logout")
            ShellState.exitSession()
        else if (id === "reboot")
            win._runSystemctl("reboot", "REBOOT")
        else if (id === "power")
            win._runSystemctl("poweroff", "POWER OFF")
    }

    function cancelOrClose() {
        if (win.confirmAction !== "") {
            win.confirmAction = ""
            confirmTick.stop()
        } else {
            ShellState.closePanel()
        }
    }

    function triggerOpen() {
        closeTimer.stop()
        win.confirmAction = ""
        confirmTick.stop()
        win.selected = 0
        win.keepOpen = true
        win.entered = false
        enterTimer.restart()
        overlay.forceActiveFocus()
    }

    Component.onCompleted: {
        if (ShellState.panel === "power") win.triggerOpen()
    }

    Connections {
        target: ShellState
        function onPanelChanged() {
            if (ShellState.panel === "power") {
                win.triggerOpen()
            } else if (win.keepOpen) {
                enterTimer.stop()
                win.confirmAction = ""
                confirmTick.stop()
                win.entered = false
                closeTimer.restart()
            }
        }
    }

    Timer {
        id: enterTimer
        interval: 20
        onTriggered: win.entered = true
    }

    Timer {
        id: closeTimer
        interval: 340
        onTriggered: {
            if (!win.shown) win.keepOpen = false
        }
    }

    Timer {
        id: confirmTick
        interval: 50
        repeat: true
        onTriggered: {
            win.confirmRemain = Math.max(0, win.confirmRemain - 50 / 3200)
            if (win.confirmRemain <= 0) {
                win.confirmAction = ""
                stop()
            }
        }
    }

    Item {
        id: overlay
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: win.cancelOrClose()
        Keys.onPressed: (ev) => {
            if (ev.key === Qt.Key_B) {
                win.cancelOrClose()
                ev.accepted = true
            } else if (ev.key === Qt.Key_Left || ev.key === Qt.Key_H) {
                win.selected = (win.selected - 1 + win.actions.length) % win.actions.length
                win.confirmAction = ""
                confirmTick.stop()
                ev.accepted = true
            } else if (ev.key === Qt.Key_Right || ev.key === Qt.Key_L || ev.key === Qt.Key_Tab) {
                win.selected = (win.selected + 1) % win.actions.length
                win.confirmAction = ""
                confirmTick.stop()
                ev.accepted = true
            } else if (ev.key === Qt.Key_Backtab) {
                win.selected = (win.selected - 1 + win.actions.length) % win.actions.length
                win.confirmAction = ""
                confirmTick.stop()
                ev.accepted = true
            } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) {
                win.trigger(win.actions[win.selected])
                ev.accepted = true
            }
        }

        // Dramatic backdrop scrim + click-outside to dismiss
        Rectangle {
            anchors.fill: parent
            color: Theme.dim
            opacity: win.entered ? 0.64 : 0
            Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 185; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: win.cancelOrClose()
        }

        // Centered rotating Mania ring motif behind the power tiles
        Item {
            id: ringDecor
            anchors.centerIn: parent
            readonly property real d: Math.min(win.screenW * 0.72, win.screenH * 0.76, 620)
            width: d
            height: d
            opacity: win.entered ? 0.28 : 0
            scale: win.entered ? 1.0 : 0.62

            Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 3.4; damping: 0.42; mass: 0.95 } }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.color: Theme.gold
                border.width: Math.max(8, Math.round(ringDecor.d * 0.024))
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.72
                height: parent.height * 0.72
                radius: width / 2
                color: "transparent"
                border.color: Theme.crimson
                border.width: Math.max(6, Math.round(ringDecor.d * 0.018))
            }
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    readonly property real ang: index * Math.PI / 2 + Math.PI / 4
                    readonly property real rad: ringDecor.d * 0.5
                    x: ringDecor.width / 2 + Math.cos(ang) * rad - width / 2
                    y: ringDecor.height / 2 + Math.sin(ang) * rad - height / 2
                    width: Math.round(18 * win.uiScale)
                    height: width
                    color: index % 2 === 0 ? Theme.gold : Theme.red
                    rotation: 45
                }
            }
            RotationAnimation on rotation {
                from: 0; to: 360; duration: 30000; loops: Animation.Infinite
                running: win.visible && !Config.reducedMotion
            }
        }

        // Centered stage: Header + symmetric tile grid + Back badge
        Column {
            id: stage
            anchors.centerIn: parent
            width: Math.max(win.gridW, headerObj.width)
            spacing: Math.round(30 * win.uiScale)

            // 1) Dropping hexagonal header
            Item {
                id: headerWrap
                anchors.horizontalCenter: parent.horizontalCenter
                width: headerObj.width
                height: headerObj.height
                opacity: win.entered ? 1 : 0
                scale: win.entered ? 1.0 : 0.82
                transform: Translate {
                    y: win.entered ? 0 : -46
                    Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 5.6; damping: 0.35; mass: 0.65 } }
                }
                Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
                Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 5.4; damping: 0.34; mass: 0.65 } }

                ManiaHeader {
                    id: headerObj
                    text: "POWER MENU"
                    minRibbonWidth: 0
                    maxRibbonWidth: win.screenW - 48
                    fontSize: Math.round(44 * win.uiScale)
                    ribbonHeight: Math.round(44 * win.uiScale)
                    pointSize: Math.round(30 * win.uiScale)
                    sidePadding: Math.round(36 * win.uiScale)
                    toothCount: 6
                }
            }

            // 2) Expressive staggered tile grid (perfectly centered rows on any screen!)
            Item {
                id: grid
                anchors.horizontalCenter: parent.horizontalCenter
                width: win.gridW
                height: win.gridH

                Repeater {
                    model: win.actions
                    delegate: Item {
                        id: tile
                        required property var modelData
                        required property int index

                        readonly property int rowIdx: Math.floor(index / win.cols)
                        readonly property int colIdx: index % win.cols
                        readonly property int itemsInRow: Math.min(win.cols, win.actions.length - rowIdx * win.cols)
                        readonly property real rowW: itemsInRow * win.tileW + (itemsInRow - 1) * win.gapX
                        readonly property real rowStartX: (win.gridW - rowW) / 2
                        readonly property bool isSelected: win.selected === index || tileMouse.containsMouse
                        readonly property bool isConfirming: win.confirmAction === modelData.id
                        readonly property real centerRel: (index - (win.actions.length - 1) / 2)

                        property bool popped: false

                        x: rowStartX + colIdx * (win.tileW + win.gapX)
                        y: rowIdx * (win.tileH + win.gapY)
                        width: win.tileW
                        height: win.tileH
                        z: isConfirming ? 12 : (isSelected ? 8 : 1)

                        Timer {
                            id: popTimer
                            interval: tile.index * 48
                            onTriggered: tile.popped = true
                        }

                        Connections {
                            target: win
                            function onEnteredChanged() {
                                if (win.entered) {
                                    tile.popped = false
                                    popTimer.restart()
                                } else {
                                    popTimer.stop()
                                    tile.popped = false
                                }
                            }
                        }

                        readonly property real entryX: centerRel * 32
                        readonly property real entryY: (index % 2 === 0 ? -52 : 52)
                        readonly property real liftY: isConfirming ? -14 : (isSelected ? -10 : 0)

                        opacity: popped ? 1 : 0
                        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }

                        // Trailing offset shadow (springs SLOWER than the black card!)
                        Item {
                            anchors.fill: parent
                            transform: Translate {
                                x: tile.popped ? 0 : tile.entryX * 1.35
                                y: tile.popped ? (tile.isSelected ? 6 : 2) : tile.entryY * 1.35
                                Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 2.9; damping: 0.39; mass: 1.08 } }
                                Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 2.9; damping: 0.39; mass: 1.08 } }
                            }

                            Slant {
                                x: 7
                                y: 7
                                width: parent.width
                                height: parent.height
                                slant: Math.round(16 * win.uiScale)
                                fill: tile.isConfirming ? Theme.gold : (tile.isSelected ? tile.modelData.accent : (tile.modelData.danger ? Theme.crimson : Theme.blue))
                                shadowVisible: false
                            }
                        }

                        // Main slanted card (springs FASTER than its shadow!)
                        Item {
                            id: tileFace
                            anchors.fill: parent
                            scale: tileMouse.pressed ? 0.92 : (tile.isConfirming ? 1.08 : (tile.isSelected ? 1.05 : 1.0))
                            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.32; mass: 0.58 } }

                            transform: Translate {
                                x: tile.popped ? 0 : tile.entryX
                                y: tile.popped ? tile.liftY : tile.entryY
                                Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.34; mass: 0.62 } }
                                Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.34; mass: 0.62 } }
                            }

                            Slant {
                                anchors.fill: parent
                                slant: Math.round(16 * win.uiScale)
                                fill: tile.isConfirming ? Theme.red : (tile.isSelected ? tile.modelData.accentDeep : Theme.ink)
                                borderColor: tile.isConfirming ? Theme.gold : (tile.isSelected ? Theme.gold : Theme.ink)
                                borderWidth: tile.isSelected || tile.isConfirming ? 4 : 3
                                shadowVisible: false
                            }

                            // Crisp floating icon circle rising higher on hover/confirm
                            Rectangle {
                                id: iconBadge
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.horizontalCenterOffset: Math.round(16 * win.uiScale * 0.14)
                                y: tile.isSelected || tile.isConfirming ? Math.round(16 * win.uiScale) : Math.round(24 * win.uiScale)
                                width: Math.round(62 * win.uiScale)
                                height: width
                                radius: width / 2
                                color: tile.isConfirming ? Theme.gold : (tile.isSelected ? Theme.ink : Theme.tagFill)
                                border.color: tile.isConfirming ? Theme.ink : (tile.isSelected ? Theme.gold : tile.modelData.accent)
                                border.width: 3
                                scale: tile.isConfirming ? 1.12 : (tile.isSelected ? 1.06 : 1.0)

                                Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.4; damping: 0.34 } }
                                Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.32 } }

                                PixelIcon {
                                    anchors.centerIn: parent
                                    kind: tile.modelData.icon
                                    size: Math.round(34 * win.uiScale)
                                    color: tile.isConfirming ? Theme.red : (tile.isSelected ? Theme.gold : tile.modelData.accent)
                                    accentColor: tile.isConfirming ? Theme.crimson : (tile.isSelected ? Theme.goldDeep : tile.modelData.accentDeep)
                                }
                            }

                            // Protruding 3D cutout label
                            CutoutText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.horizontalCenterOffset: -Math.round(16 * win.uiScale * 0.14)
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: tile.isSelected || tile.isConfirming ? Math.round(18 * win.uiScale) : Math.round(12 * win.uiScale)
                                text: tile.isConfirming ? tile.modelData.confirmLabel : tile.modelData.label
                                uppercase: true
                                color: tile.isConfirming ? Theme.gold : (tile.isSelected ? Theme.gold : Theme.white)
                                bottomColor: (tile.isConfirming || tile.isSelected) ? Theme.goldDeep : "transparent"
                                outlineColor: Theme.ink
                                shadowColor: Theme.ink
                                outlineWidth: 2.6
                                shadowX: 2
                                shadowY: 2.5
                                shadowSteps: 2
                                font.family: Theme.logoFamily
                                font.pixelSize: Math.max(13, Math.round(18 * win.uiScale))
                                font.letterSpacing: 0.8

                                Behavior on anchors.bottomMargin { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.34 } }
                            }

                            // Countdown bar during double-tap confirm
                            Item {
                                visible: tile.isConfirming
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: Math.round(20 * win.uiScale)
                                anchors.rightMargin: Math.round(20 * win.uiScale)
                                anchors.bottomMargin: 4
                                height: 5

                                Rectangle { anchors.fill: parent; color: Theme.ink }
                                Rectangle {
                                    width: parent.width * win.confirmRemain
                                    height: parent.height
                                    color: Theme.gold
                                }
                            }

                            MouseArea {
                                id: tileMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.selected = tile.index
                                onClicked: win.trigger(tile.modelData)
                            }
                        }
                    }
                }
            }

            // 3) Cancel badge + keyboard hint
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Math.round(10 * win.uiScale)
                opacity: win.entered ? 1 : 0
                transform: Translate {
                    y: win.entered ? 0 : 28
                    Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 4.8; damping: 0.36; mass: 0.72 } }
                }
                Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

                BackBadge {
                    anchors.horizontalCenter: parent.horizontalCenter
                    badgeSize: Math.round(34 * win.uiScale)
                    labelSize: Math.round(17 * win.uiScale)
                    keyText: "B"
                    label: win.confirmAction !== "" ? "CANCEL CONFIRM" : "CANCEL"
                    onClicked: win.cancelOrClose()
                }

                CutoutText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.confirmAction !== ""
                        ? "CLICK AGAIN OR PRESS ENTER TO CONFIRM"
                        : "ARROWS / TAB: SELECT   ENTER: GO   ESC: CLOSE"
                    color: win.confirmAction !== "" ? Theme.gold : Theme.white
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 1.8
                    shadowX: 1
                    shadowY: 1.5
                    shadowSteps: 1
                    font.family: Theme.monoFamily
                    font.pixelSize: Math.max(10, Math.round(11 * win.uiScale))
                }
            }
        }
    }
}
