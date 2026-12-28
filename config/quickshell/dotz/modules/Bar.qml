import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import "bar"

// Clean Sonic Mania top bar:
// - Left: pure black slanted workspace chips with popping 3D cutout numbers
// - Center: bounded cobalt-blue clock pill (opens Control Center on click)
// - Right: grouped system meters (CPU, RAM, Battery) + one unified black dock
//   containing all tray icons (WiFi, USB, etc.) and the pixel speaker/mute icon.
PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData
    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    readonly property real barWidth: Math.min(1380, modelData.width - 40)
    readonly property bool isActiveScreen: (ShellState.screen === modelData) || (!ShellState.screen && modelData === Quickshell.screens[0])
    readonly property bool hubOpen: isActiveScreen && ShellState.panel === "dashboard"
    readonly property real expandTargetH: Math.min(680, Math.max(460, modelData.height - 104))
    property bool hubKeepOpen: false
    property real yellowExtraH: 0
    property real redExtraH: 0
    property real redLagX: 0
    property real redLagY: 0
    property real redOpacity: 0
    property real contentOpacity: 0
    property real contentDropY: -22
    property real faceBounceY: 0
    property real backdropOpacity: 0

    WlrLayershell.layer: WlrLayer.Top
    // Exclusive zone is reserved by a separate top-edge-only `barReserve`
    // PanelWindow in shell.qml (wlr-layer-shell ignores exclusiveZone on
    // surfaces anchored to all 4 edges!). Keeping this surface fixed
    // full-screen gives ZERO Wayland resize flicker on expand/collapse.
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0

    // CRITICAL: Keep PanelWindow at a FIXED full-screen height so Wayland/Hyprland
    // NEVER resizes the surface buffer on open/close (eliminates the close flicker
    // 100%!). Use native Wayland input mask so clicks pass right through below the bar!
    mask: (win.hubOpen || win.hubKeepOpen)
        ? fullMask
        : (topAutoHide.revealed ? revealedBarMask : hiddenBarMask)

    Region { id: fullMask; item: fullInputMask }
    Region { id: revealedBarMask; item: collapsedInputMask }
    Region { id: hiddenBarMask; item: topEdgeTrigger }

    // Shared KDE Plasma Auto-Hide Engine for the Mania top bar too!
    readonly property bool autoHideEnabled: !!Config.get("bar.autoHide", false) || !!PluginManager.getSetting("mania", "autoHide", false)
    AutoHideController {
        id: topAutoHide
        enabled: win.autoHideEnabled
        holdOpen: win.hubOpen || win.hubKeepOpen || ShellState.panel === "mediaPopup" || ShellState.panel === "trayMenu" || ShellState.panel === "controlCenter" || ShellState.panel === "notifications"
        edgeHovered: topEdgeHover.hovered
        panelHovered: topBarHover.hovered
        revealDelayMs: 220
        hideDelayMs: 420
        edgeTriggerPx: 6
    }

    // Span FULL monitor edge-to-edge (ZERO horizontal margins!) so the dim
    // backdrop covers 100% of the screen cleanly with zero cut-out shadow!
    margins {
        top: 0
        bottom: 0
        left: 0
        right: 0
    }
    color: "transparent"
    WlrLayershell.namespace: "dotz-bar"
    WlrLayershell.keyboardFocus: win.hubOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Connections {
        target: ShellState
        function onPanelChanged() {
            if (!win.isActiveScreen) return
            if (ShellState.panel === "dashboard") {
                hubOutAnim.stop()
                win.hubKeepOpen = true
                hubInAnim.restart()
            } else if (win.hubKeepOpen) {
                hubInAnim.stop()
                hubOutAnim.restart()
            }
        }
    }

    // EXPRESSIVE OPEN: Yellow body shoots down FAST with juicy OutBack overshoot,
    // while crimson-red (#C80800) offset backing trails noticeably SLOWER with
    // diagonal lag, content drops into place, and the Bar itself does a tiny pop!
    ParallelAnimation {
        id: hubInAnim
        SequentialAnimation {
            NumberAnimation { target: win; property: "faceBounceY"; from: 0; to: 3; duration: 95; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "faceBounceY"; to: 0; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
        }
        NumberAnimation { target: win; property: "backdropOpacity"; from: 0; to: 0.44; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "redOpacity"; from: 0; to: 1.0; duration: 140; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "yellowExtraH"; from: 0; to: win.expandTargetH; duration: 270; easing.type: Easing.OutBack; easing.overshoot: 1.32 }
        NumberAnimation { target: win; property: "redExtraH"; from: 0; to: win.expandTargetH; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.48 }
        NumberAnimation { target: win; property: "redLagX"; from: 26; to: 0; duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
        NumberAnimation { target: win; property: "redLagY"; from: 16; to: 0; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
        NumberAnimation { target: win; property: "contentOpacity"; from: 0; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "contentDropY"; from: -24; to: 0; duration: 310; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
    }

    // EXPRESSIVE CLOSE (ZERO FLICKER!): Cartoon anticipation dip downward, then
    // fast whip-retract straight back behind `face` while the crimson backing
    // lags slower behind. Surface NEVER resizes -> 0.00% Wayland flicker!
    SequentialAnimation {
        id: hubOutAnim
        // 1) Crisp anticipation wind-up downward
        ParallelAnimation {
            NumberAnimation { target: win; property: "yellowExtraH"; to: win.expandTargetH + 22; duration: 85; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "redExtraH"; to: win.expandTargetH + 10; duration: 95; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "contentDropY"; to: 6; duration: 85; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "faceBounceY"; to: 2; duration: 85; easing.type: Easing.OutCubic }
        }
        // 2) Fast whip-retract straight back up into the Bar (red trails slower!)
        ParallelAnimation {
            NumberAnimation { target: win; property: "contentOpacity"; to: 0; duration: 115; easing.type: Easing.InQuad }
            NumberAnimation { target: win; property: "contentDropY"; to: -28; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "yellowExtraH"; to: 0; duration: 215; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "redExtraH"; to: 0; duration: 300; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "redLagX"; to: 18; duration: 280; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "redLagY"; to: 10; duration: 280; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "redOpacity"; to: 0; duration: 280; easing.type: Easing.InQuad }
            NumberAnimation { target: win; property: "backdropOpacity"; to: 0; duration: 220; easing.type: Easing.InQuad }
            NumberAnimation { target: win; property: "faceBounceY"; to: 0; duration: 200; easing.type: Easing.OutCubic }
        }
        ScriptAction {
            script: {
                if (!win.hubOpen) {
                    win.yellowExtraH = 0
                    win.redExtraH = 0
                    win.redLagX = 0
                    win.redLagY = 0
                    win.redOpacity = 0
                    win.contentOpacity = 0
                    win.contentDropY = -22
                    win.faceBounceY = 0
                    if (hubLoader.item) hubLoader.item.shadowKickX = 0
                    win.hubKeepOpen = false
                }
            }
        }
    }

    readonly property bool showMedia: Config.barAlwaysShowMedia && !!PluginManager.getSetting("mania", "showMediaWidget", true) && PluginManager.hasWidget("media")
    readonly property bool showMeters: !!PluginManager.getSetting("mania", "showMeters", true)
    readonly property bool showWorkspaces: PluginManager.hasWidget("workspaces")
    readonly property bool showClock: PluginManager.hasWidget("clock")
    readonly property bool showVolume: PluginManager.hasWidget("volume")
    readonly property bool showControl: PluginManager.hasWidget("control")
    readonly property bool showNotifs: PluginManager.hasWidget("notifications")
    readonly property bool compactMedia: barWidth < Math.max(Config.barCompactMediaWidth, 1080)
    readonly property bool metersFit: barWidth >= 880
    readonly property var workspaces: Workspaces.all
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isPresent && battery.percentage >= 0
    readonly property bool batteryCharging: hasBattery && (battery.state === 1 || battery.state === 5)
    readonly property bool hasTray: SystemTray.items && SystemTray.items.values.length > 0

    function openTrayMenu(item, mx, my) {
        if (item.menu) {
            ShellState.openTrayMenu(item.menu, item.tooltipTitle || item.title || item.id || "MENU", mx)
            return
        }
        try {
            item.display(win, Math.round(mx), Math.round(my))
        } catch (e) {
            try {
                item.activate()
            } catch (e2) {}
        }
    }

    // Full-screen Wayland input mask & seamless edge-to-edge dim backdrop
    // (covers the ENTIRE monitor cleanly — just like NotificationCenter & Launcher!)
    Item { id: fullInputMask; anchors.fill: parent }
    Item {
        id: topEdgeTrigger
        x: 0
        y: 0
        width: win.width
        height: topAutoHide.edgeTriggerPx
        HoverHandler { id: topEdgeHover }

        Rectangle {
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: 180
            height: 2
            color: Theme.gold
            opacity: (win.autoHideEnabled && !topAutoHide.revealed && topEdgeHover.hovered) ? 0.85 : 0.0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }
    }
    Item {
        id: collapsedInputMask
        x: bar.x
        y: 0
        width: bar.width
        height: Config.barReserveHeight
        HoverHandler { id: topBarHover }
    }

    Rectangle {
        visible: win.hubOpen || win.hubKeepOpen
        anchors.fill: parent
        color: Theme.dim
        opacity: win.backdropOpacity
        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.closePanel()
        }
    }

    Item {
        id: bar
        width: win.barWidth
        height: parent.height
        anchors.horizontalCenter: parent.horizontalCenter
        transform: Translate {
            y: topAutoHide.revealed ? 0 : -(Config.barReserveHeight + 12)
            Behavior on y {
                enabled: !Config.reducedMotion
                NumberAnimation { duration: 190; easing.type: topAutoHide.revealed ? Easing.OutCubic : Easing.InCubic }
            }
        }

        // 1) Crisp crimson-red (#C80800) offset backing strictly BELOW face (z: 2)
        Rectangle {
            id: redBackdrop
            z: 2
            visible: win.redExtraH > 1 && win.redOpacity > 0.01
            opacity: win.redOpacity
            x: 8 + win.redLagX + (hubLoader.item ? hubLoader.item.shadowKickX : 0)
            y: 66 + win.redLagY
            width: Math.max(0, bar.width - 18)
            height: Math.max(0, win.redExtraH)
            color: Theme.crimson
            border.color: Theme.ink
            border.width: 3
        }

        // 2) Unified expanding yellow Bar body strictly BELOW face (z: 5)
        Rectangle {
            id: expandedBody
            z: 5
            visible: win.yellowExtraH > 1
            x: 0
            y: 62 + win.faceBounceY
            width: Math.max(0, bar.width - 18)
            height: Math.max(0, win.yellowExtraH)
            color: Theme.canvas
            clip: true

            Behavior on color {
                enabled: !Config.reducedMotion
                ColorAnimation { duration: 220; easing.type: Easing.OutCubic }
            }

            // Left / Right / Bottom black borders ONLY (no top border seam!)
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: 3.5; color: Theme.ink; z: 45
            }
            Rectangle {
                anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: 3.5; color: Theme.ink; z: 45
            }
            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 3.5; color: Theme.ink; z: 45
            }

            // Swallow clicks inside the expanded menu
            MouseArea { anchors.fill: parent }

            Loader {
                id: hubLoader
                active: win.hubOpen || win.hubKeepOpen
                anchors.horizontalCenter: parent.horizontalCenter
                y: 4
                width: Math.min(1180, Math.max(600, expandedBody.width - 12))
                height: Math.max(460, win.expandTargetH - 8)

                sourceComponent: Dashboard {
                    visible: win.yellowExtraH > 12 && win.contentOpacity > 0.01
                    opacity: win.contentOpacity
                    transform: Translate { y: win.contentDropY }
                    menuWidth: Math.min(1180, Math.max(600, expandedBody.width - 12))
                    menuHeight: Math.max(460, win.expandTargetH - 8)
                    active: win.hubOpen
                }
            }
        }

        // 3) Smoothly cross-faded collapsed bar shadow (z: 1) — zero pop!
        Slant {
            z: 1
            x: 5
            y: 15 + win.faceBounceY
            width: bar.width
            height: 54
            slant: 18
            fill: Theme.ink
            shadowVisible: false
            opacity: Math.max(0, 1 - win.redOpacity)
        }

        // 4) Main yellow Top Bar ALWAYS pinned cleanly on TOP (z: 10) — nothing can flicker over it!
        Slant {
            id: face
            z: 10
            x: 0
            y: 10 + win.faceBounceY
            width: bar.width
            height: 54
            slant: 18
            fill: Theme.canvas
            borderColor: Theme.ink
            borderWidth: 3.5
            shadowVisible: false
            padLeft: 18
            padRight: 18

            // Crisp tri-color Mania bottom-center trim
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: -2
                spacing: 0
                Rectangle { width: 48; height: 5; color: Theme.red }
                Rectangle { width: 32; height: 5; color: Theme.blue }
                Rectangle { width: 48; height: 5; color: Theme.green }
            }

            // ---------------- LEFT (WORKSPACES — STRICTLY CLAMPED LEFT OF CLOCK!) ----------------
            BarWorkspaces {
                id: leftRow
                visible: win.showWorkspaces
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                maxWidth: Math.max(64, ((face.width - clockBox.naturalW) / 2) - 34)
                workspaces: win.workspaces
            }

            // ---------------- RIGHT ----------------
            Row {
                id: rightRow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                // Compact media chip (ALWAYS visible even with no active player/signal!)
                BarMediaChip {
                    visible: win.showMedia
                    compact: win.compactMedia
                    animActive: topAutoHide.revealed
                    anchors.verticalCenter: parent.verticalCenter
                }

                // System meters grouped together: CPU, RAM, and Battery/Charger
                Item {
                    visible: win.showMeters && win.metersFit
                    width: visible ? meters.width : 0
                    height: 30
                    anchors.verticalCenter: parent.verticalCenter

                    Row {
                        id: meters
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        BlockMeter {
                            width: 60
                            height: 28
                            slant: 6
                            segments: 8
                            fontSize: 11
                            trackColor: Theme.ink
                            borderColor: Theme.ink
                            value: SysStats.cpu
                            color: SysStats.cpu > 0.85 ? Theme.red : Theme.cyan
                        }
                        BlockMeter {
                            width: 60
                            height: 28
                            slant: 6
                            segments: 8
                            fontSize: 11
                            trackColor: Theme.ink
                            borderColor: Theme.ink
                            value: SysStats.mem
                            color: Theme.gold
                        }
                        Item {
                            id: batteryWrap
                            visible: win.hasBattery
                            width: visible ? 60 : 0
                            height: 28

                            BlockMeter {
                                anchors.fill: parent
                                slant: 6
                                segments: 8
                                fontSize: 11
                                trackColor: Theme.ink
                                borderColor: Theme.ink
                                value: win.hasBattery ? win.battery.percentage : 0
                                charging: win.batteryCharging
                                animActive: topAutoHide.revealed
                                color: win.batteryCharging ? Theme.green
                                    : (win.battery.percentage > 0.3 ? Theme.green
                                    : (win.battery.percentage > 0.15 ? Theme.goldDeep : Theme.red))
                            }

                            // Crisp animated vector lightning bolt badge while charging
                            Item {
                                id: boltBadge
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.rightMargin: -5
                                anchors.topMargin: -6
                                width: 14
                                height: 18
                                scale: win.batteryCharging ? 1.0 : 0.0
                                opacity: win.batteryCharging ? 1.0 : 0.0
                                transformOrigin: Item.Center

                                QtObject {
                                    id: boltPulse
                                    property real p: 0
                                    SequentialAnimation on p {
                                        running: win.batteryCharging && win.visible && topAutoHide.revealed && !Config.reducedMotion
                                        loops: Animation.Infinite
                                        NumberAnimation { to: 1.0; duration: 480; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 0.0; duration: 480; easing.type: Easing.InOutSine }
                                        onRunningChanged: if (!running) boltPulse.p = 0
                                    }
                                }

                                Behavior on scale { SpringAnimation { spring: 6.5; damping: 0.34 } }
                                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                Shape {
                                    anchors.fill: parent
                                    scale: 1.0 + boltPulse.p * 0.18
                                    transformOrigin: Item.Center
                                    ShapePath {
                                        fillColor: boltPulse.p > 0.5 ? Theme.white : Theme.gold
                                        strokeColor: Theme.ink
                                        strokeWidth: 1.8
                                        joinStyle: ShapePath.MiterJoin
                                        startX: 9; startY: 0
                                        PathLine { x: 2; y: 9.5 }
                                        PathLine { x: 6.8; y: 9.5 }
                                        PathLine { x: 5; y: 18 }
                                        PathLine { x: 12; y: 7.5 }
                                        PathLine { x: 7.2; y: 7.5 }
                                        PathLine { x: 9; y: 0 }
                                    }
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (m) => {
                            if (m.button === Qt.RightButton) ShellState.togglePanel("dashboard")
                            else TaskMgr.toggleWindow()
                        }
                    }
                }

                // Unified right-end dock: Tray icons (WiFi, USB, etc.) + Mute/Speaker + Bell
                BarUtilityDock {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: win.hasTray || win.showControl || win.showVolume || win.showNotifs
                    hasTray: win.hasTray
                    showControl: win.showControl
                    showVolume: win.showVolume
                    showNotifs: win.showNotifs
                    onTrayClicked: (item, sx, sy) => win.openTrayMenu(item, sx, sy)
                }
            }

            // ---------------- CENTER SLOT (LOCKED TO TRUE BAR CENTER!) ----------------
            // Anchored to `parent` (NOT between leftRow and rightRow) so adding or
            // removing workspaces NEVER shifts the clock! Only yields on tiny screens.
            BarClockChip {
                id: clockBox
                visible: win.showClock
                readonly property real minX: leftRow.x + leftRow.width + 12
                readonly property real maxX: rightRow.x - width - 12
                readonly property real trueCenterX: (parent.width - width) / 2
                width: Math.min(naturalW, Math.max(80, rightRow.x - minX - 12))
                x: minX <= maxX ? Math.max(minX, Math.min(trueCenterX, maxX)) : trueCenterX
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -4
            }
        }
    }
}
