import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.core.kit
import "components"
import qs.services
import qs.core.behaviors
import "bar"

// Split Sonic Mania top bar + lazy full-screen expanding Hub overlay:
// - `dotz-bar`: slim top-edge-only PanelWindow (~10% of full-screen VRAM!).
// - `dotz-hub`: LazyLoader-backed full-screen PanelWindow created ONLY while
//   the Hub is open or animating out (0 bytes of GPU swapchain at idle!).
Item {
    id: host

    required property ShellScreen modelData

    readonly property real barWidth: Math.min(1380, modelData.width - 40)
    readonly property int barSurfaceH: Math.max(106, Config.barReserveHeight + 34)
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
    property real shadowKickX: 0

    readonly property bool autoHideEnabled: !!Config.get("bar.autoHide", false) || !!PluginManager.getSetting(PluginManager.activeUiId, "autoHide", false)
    readonly property bool showMedia: Config.barAlwaysShowMedia && !!PluginManager.getSetting(PluginManager.activeUiId, "showMediaWidget", true) && PluginManager.hasWidget("media")
    readonly property bool showMeters: !!PluginManager.getSetting(PluginManager.activeUiId, "showMeters", true)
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

    AutoHideController {
        id: topAutoHide
        enabled: host.autoHideEnabled
        holdOpen: host.hubOpen || host.hubKeepOpen || ShellState.panel === "mediaPopup" || ShellState.panel === "trayMenu" || ShellState.panel === "controlCenter" || ShellState.panel === "notifications"
        edgeHovered: topEdgeHoverProxy.hovered
        panelHovered: topBarHover.hovered || topZoneHover.hovered
        revealDelayMs: 90
        hideDelayMs: 420
        edgeTriggerPx: 8
    }

    Connections {
        target: ShellState
        function onPanelChanged() {
            if (!host.isActiveScreen) return
            if (ShellState.panel === "dashboard") {
                hubOutAnim.stop()
                host.hubKeepOpen = true
                hubInAnim.restart()
            } else if (host.hubKeepOpen) {
                hubInAnim.stop()
                hubOutAnim.restart()
            }
        }
    }

    // EXPRESSIVE OPEN: Yellow body shoots down fast while crimson backing lags diagonally
    ParallelAnimation {
        id: hubInAnim
        SequentialAnimation {
            NumberAnimation { target: host; property: "faceBounceY"; from: 0; to: 3; duration: 95; easing.type: Easing.OutCubic }
            NumberAnimation { target: host; property: "faceBounceY"; to: 0; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
        }
        NumberAnimation { target: host; property: "backdropOpacity"; from: 0; to: 0.44; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { target: host; property: "redOpacity"; from: 0; to: 1.0; duration: 140; easing.type: Easing.OutCubic }
        NumberAnimation { target: host; property: "yellowExtraH"; from: 0; to: host.expandTargetH; duration: 270; easing.type: Easing.OutBack; easing.overshoot: 1.32 }
        NumberAnimation { target: host; property: "redExtraH"; from: 0; to: host.expandTargetH; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.48 }
        NumberAnimation { target: host; property: "redLagX"; from: 26; to: 0; duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
        NumberAnimation { target: host; property: "redLagY"; from: 16; to: 0; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
        NumberAnimation { target: host; property: "contentOpacity"; from: 0; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
        NumberAnimation { target: host; property: "contentDropY"; from: -24; to: 0; duration: 310; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
    }

    // EXPRESSIVE CLOSE: anticipation dip then whip-retract, then lazy hub surface unloads
    SequentialAnimation {
        id: hubOutAnim
        ParallelAnimation {
            NumberAnimation { target: host; property: "yellowExtraH"; to: host.expandTargetH + 22; duration: 85; easing.type: Easing.OutCubic }
            NumberAnimation { target: host; property: "redExtraH"; to: host.expandTargetH + 10; duration: 95; easing.type: Easing.OutCubic }
            NumberAnimation { target: host; property: "contentDropY"; to: 6; duration: 85; easing.type: Easing.OutCubic }
            NumberAnimation { target: host; property: "faceBounceY"; to: 2; duration: 85; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: host; property: "contentOpacity"; to: 0; duration: 115; easing.type: Easing.InQuad }
            NumberAnimation { target: host; property: "contentDropY"; to: -28; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: host; property: "yellowExtraH"; to: 0; duration: 215; easing.type: Easing.InCubic }
            NumberAnimation { target: host; property: "redExtraH"; to: 0; duration: 300; easing.type: Easing.InCubic }
            NumberAnimation { target: host; property: "redLagX"; to: 18; duration: 280; easing.type: Easing.InCubic }
            NumberAnimation { target: host; property: "redLagY"; to: 10; duration: 280; easing.type: Easing.InCubic }
            NumberAnimation { target: host; property: "redOpacity"; to: 0; duration: 280; easing.type: Easing.InQuad }
            NumberAnimation { target: host; property: "backdropOpacity"; to: 0; duration: 220; easing.type: Easing.InQuad }
            NumberAnimation { target: host; property: "faceBounceY"; to: 0; duration: 200; easing.type: Easing.OutCubic }
        }
        ScriptAction {
            script: {
                if (!host.hubOpen) {
                    host.yellowExtraH = 0
                    host.redExtraH = 0
                    host.redLagX = 0
                    host.redLagY = 0
                    host.redOpacity = 0
                    host.contentOpacity = 0
                    host.contentDropY = -22
                    host.faceBounceY = 0
                    host.shadowKickX = 0
                    host.hubKeepOpen = false
                }
            }
        }
    }

    function openTrayMenu(item, mx, my) {
        if (item.menu) {
            ShellState.openTrayMenu(item.menu, item.tooltipTitle || item.title || item.id || "MENU", mx)
            return
        }
        try {
            item.display(barWin, Math.round(mx), Math.round(my))
        } catch (e) {
            try {
                item.activate()
            } catch (e2) {}
        }
    }

    // ==================== 1) SLIM TOP-EDGE BAR SURFACE ====================
    PanelWindow {
        id: barWin
        screen: host.modelData
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: host.barSurfaceH
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: host.autoHideEnabled ? 0 : Config.barReserveHeight
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "dotz-bar"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        // Always-valid single Region switched cleanly in-place when revealed/hidden
        mask: Region {
            id: barMask
            item: topAutoHide.revealed ? collapsedInputMask : topEdgeTrigger
        }

        // Top-edge reveal strip (full width, MouseArea guarantees wl_pointer.enter on Wayland)
        Item {
            id: topEdgeTrigger
            z: 200
            x: 0
            y: 0
            width: barWin.width
            height: topAutoHide.edgeTriggerPx

            Rectangle {
                anchors.fill: parent
                color: "transparent"
            }

            MouseArea {
                id: topEdgeMouse
                anchors.fill: parent
                enabled: host.autoHideEnabled
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                onContainsMouseChanged: topEdgeHoverProxy.hovered = containsMouse
            }

            QtObject {
                id: topEdgeHoverProxy
                property bool hovered: false
            }

            Rectangle {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: 180
                height: 2
                color: Theme.gold
                opacity: (host.autoHideEnabled && !topAutoHide.revealed && topEdgeMouse.containsMouse) ? 0.85 : 0.0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
        }

        Item {
            id: collapsedInputMask
            x: Math.max(0, Math.round((barWin.width - width) / 2))
            y: 0
            width: Math.min(barWin.width, host.barWidth + 24)
            height: Math.min(barWin.height, Math.max(Config.barReserveHeight, 74))
            HoverHandler { id: topZoneHover }
        }

        Item {
            id: bar
            width: host.barWidth
            height: barWin.height
            anchors.horizontalCenter: parent.horizontalCenter
            // Passive HoverHandler on `bar` itself stays true over ALL child MouseAreas/buttons!
            HoverHandler { id: topBarHover }
            transform: Translate {
                y: topAutoHide.revealed ? 0 : -(Config.barReserveHeight + 12)
                Behavior on y {
                    enabled: !Config.reducedMotion
                    NumberAnimation { duration: 190; easing.type: topAutoHide.revealed ? Easing.OutCubic : Easing.InCubic }
                }
            }

            // Collapsed bar shadow (cross-fades when Hub opens)
            Slant {
                z: 1
                x: 5
                y: 15 + host.faceBounceY
                width: bar.width
                height: 54
                slant: 18
                fill: Theme.ink
                shadowVisible: false
                opacity: Math.max(0, 1 - host.redOpacity)
            }

            // Main Top Bar face
            Slant {
                id: face
                z: 10
                x: 0
                y: 10 + host.faceBounceY
                width: bar.width
                height: 54
                slant: 18
                fill: Theme.canvas
                borderColor: Theme.ink
                borderWidth: 3.5
                shadowVisible: false
                padLeft: 18
                padRight: 18

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -2
                    spacing: 0
                    Rectangle { width: 48; height: 5; color: Theme.red }
                    Rectangle { width: 32; height: 5; color: Theme.blue }
                    Rectangle { width: 48; height: 5; color: Theme.green }
                }

                // LEFT: Workspaces (zero objects & zero event listeners when hidden)
                Loader {
                    id: leftRow
                    active: host.showWorkspaces
                    visible: active
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    sourceComponent: Component {
                        BarWorkspaces {
                            maxWidth: Math.max(64, ((face.width - clockBox.naturalW) / 2) - 34)
                            workspaces: host.workspaces
                        }
                    }
                }

                // RIGHT: Media, Meters & Utility Dock
                Row {
                    id: rightRow
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Loader {
                        id: mediaLoader
                        active: host.showMedia
                        visible: active
                        anchors.verticalCenter: parent.verticalCenter
                        onLoaded: rightRow.forceLayout()
                        sourceComponent: Component {
                            BarMediaChip {
                                compact: host.compactMedia
                                animActive: topAutoHide.revealed
                            }
                        }
                    }

                    Loader {
                        id: metersLoader
                        active: host.showMeters && host.metersFit
                        visible: active
                        anchors.verticalCenter: parent.verticalCenter
                        onLoaded: rightRow.forceLayout()
                        sourceComponent: Component {
                            Item {
                                implicitWidth: meters.implicitWidth
                                implicitHeight: 30

                        Row {
                            id: meters
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            BlockMeter {
                                width: 60; height: 28; slant: 6; segments: 8; fontSize: 11
                                trackColor: Theme.ink; borderColor: Theme.ink
                                value: SysStats.cpu
                                color: SysStats.cpu > 0.85 ? Theme.red : Theme.cyan
                            }
                            BlockMeter {
                                width: 60; height: 28; slant: 6; segments: 8; fontSize: 11
                                trackColor: Theme.ink; borderColor: Theme.ink
                                value: SysStats.mem
                                color: Theme.gold
                            }
                            Item {
                                id: batteryWrap
                                visible: host.hasBattery
                                width: visible ? 60 : 0
                                height: 28

                                BlockMeter {
                                    anchors.fill: parent
                                    slant: 6; segments: 8; fontSize: 11
                                    trackColor: Theme.ink; borderColor: Theme.ink
                                    value: host.hasBattery ? host.battery.percentage : 0
                                    charging: host.batteryCharging
                                    animActive: topAutoHide.revealed
                                    color: host.batteryCharging ? Theme.green
                                        : (host.battery.percentage > 0.3 ? Theme.green
                                        : (host.battery.percentage > 0.15 ? Theme.goldDeep : Theme.red))
                                }

                                Item {
                                    id: boltBadge
                                    anchors.right: parent.right; anchors.top: parent.top
                                    anchors.rightMargin: -5; anchors.topMargin: -6
                                    width: 14; height: 18
                                    scale: host.batteryCharging ? 1.0 : 0.0
                                    opacity: host.batteryCharging ? 1.0 : 0.0
                                    transformOrigin: Item.Center

                                    QtObject {
                                        id: boltPulse
                                        property real p: 0
                                        SequentialAnimation on p {
                                            running: host.batteryCharging && barWin.visible && topAutoHide.revealed && !Config.reducedMotion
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
                }
            }

                    BarUtilityDock {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: host.hasTray || host.showControl || host.showVolume || host.showNotifs
                        hasTray: host.hasTray
                        showControl: host.showControl
                        showVolume: host.showVolume
                        showNotifs: host.showNotifs
                        onTrayClicked: (item, sx, sy) => host.openTrayMenu(item, sx, sy)
                    }
                }

                // CENTER: Clock locked to true center
                BarClockChip {
                    id: clockBox
                    visible: host.showClock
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

    // ==================== 2) LAZY FULL-SCREEN HUB OVERLAY ====================
    LazyLoader {
        active: host.hubOpen || host.hubKeepOpen

        PanelWindow {
            id: hubWin
            screen: host.modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "dotz-hub"
            WlrLayershell.keyboardFocus: host.hubOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Rectangle {
                anchors.fill: parent
                color: Theme.dim
                opacity: host.backdropOpacity
                MouseArea {
                    anchors.fill: parent
                    onClicked: ShellState.closePanel()
                }
            }

            Item {
                width: host.barWidth
                height: parent.height
                anchors.horizontalCenter: parent.horizontalCenter
                focus: host.hubOpen
                Keys.onEscapePressed: ShellState.closePanel()

                // Crimson trailing backing
                Rectangle {
                    z: 2
                    visible: host.redExtraH > 1 && host.redOpacity > 0.01
                    opacity: host.redOpacity
                    x: 8 + host.redLagX + host.shadowKickX
                    y: 66 + host.redLagY
                    width: Math.max(0, host.barWidth - 18)
                    height: Math.max(0, host.redExtraH)
                    color: Theme.crimson
                    border.color: Theme.ink
                    border.width: 3
                }

                // Expanding yellow body
                Rectangle {
                    id: expandedBody
                    z: 5
                    visible: host.yellowExtraH > 1
                    x: 0
                    y: 62 + host.faceBounceY
                    width: Math.max(0, host.barWidth - 18)
                    height: Math.max(0, host.yellowExtraH)
                    color: Theme.canvas
                    clip: true

                    Behavior on color {
                        enabled: !Config.reducedMotion
                        ColorAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }

                    Rectangle { anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 3.5; color: Theme.ink; z: 45 }
                    Rectangle { anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 3.5; color: Theme.ink; z: 45 }
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 3.5; color: Theme.ink; z: 45 }

                    MouseArea { anchors.fill: parent }

                    Dashboard {
                        id: dash
                        visible: host.yellowExtraH > 12 && host.contentOpacity > 0.01
                        opacity: host.contentOpacity
                        transform: Translate { y: host.contentDropY }
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 4
                        menuWidth: Math.min(1180, Math.max(600, expandedBody.width - 12))
                        menuHeight: Math.max(460, host.expandTargetH - 8)
                        width: menuWidth
                        height: menuHeight
                        active: host.hubOpen
                        onShadowKickXChanged: host.shadowKickX = shadowKickX
                    }
                }
            }
        }
    }
}
