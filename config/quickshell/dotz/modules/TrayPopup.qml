import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// 100% custom Sonic Mania System Tray Menu:
// - Cohesive Mania palette: vivid #F8D000 frame with #0028D8 cobalt shadow,
//   deep midnight-indigo (#0B1240) rows so BOTH dark and light tray icons pop,
//   and #0028D8 cobalt hover with #F8E000 gold text + #C80800 crimson under-bar!
// - Expressive Notification-style wind-up recoil + whip-slide exit with trailing shadow.
// - Staggered per-row cascade on open.
Item {
    id: win
    anchors.fill: parent
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "trayMenu"
    property bool keepOpen: false
    property bool rowsShown: false
    property real popY: -44
    property real shadowY: -72
    property real shadowX: 16
    property real popOpacity: 0
    property real popScale: 0.90

    property var menuStack: []
    property var currentHandle: menuStack.length > 0 ? menuStack[menuStack.length - 1].handle : ShellState.trayMenuHandle
    property string currentTitle: menuStack.length > 0 ? menuStack[menuStack.length - 1].title : ShellState.trayMenuTitle

    QsMenuOpener {
        id: opener
        menu: win.currentHandle
    }

    function triggerOpen() {
        exitAnim.stop()
        win.menuStack = []
        win.keepOpen = true
        win.rowsShown = false
        enterAnim.restart()
        rowsTimer.restart()
        overlay.forceActiveFocus()
    }

    Component.onCompleted: {
        if (ShellState.panel === "trayMenu") win.triggerOpen()
    }

    Connections {
        target: ShellState
        function onPanelChanged() {
            if (ShellState.panel === "trayMenu") {
                win.triggerOpen()
            } else if (win.keepOpen) {
                enterAnim.stop()
                rowsTimer.stop()
                win.rowsShown = false
                exitAnim.restart()
            }
        }
        function onTrayMenuHandleChanged() {
            if (ShellState.panel === "trayMenu") {
                win.menuStack = []
                win.rowsShown = false
                rowsTimer.restart()
            }
        }
    }

    Timer {
        id: rowsTimer
        interval: 40
        onTriggered: win.rowsShown = true
    }

    // Expressive parallax entrance (card snaps fast, shadow trails behind!)
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: win; property: "popOpacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "popY"; from: -46; to: 0; duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        NumberAnimation { target: win; property: "shadowY"; from: -76; to: 0; duration: 340; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
        NumberAnimation { target: win; property: "shadowX"; from: 18; to: 0; duration: 320; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "popScale"; from: 0.90; to: 1.0; duration: 230; easing.type: Easing.OutBack; easing.overshoot: 1.28 }
    }

    // Expressive wind-up recoil down + whip up off-screen (shadow trails!)
    SequentialAnimation {
        id: exitAnim
        ParallelAnimation {
            NumberAnimation { target: win; property: "popY"; to: 12; duration: 75; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "shadowY"; to: 4; duration: 90; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "popScale"; to: 1.03; duration: 75; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: win; property: "popY"; to: -56; duration: 190; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "shadowY"; to: -32; duration: 245; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "shadowX"; to: 14; duration: 230; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "popScale"; to: 0.91; duration: 190; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "popOpacity"; to: 0; duration: 185; easing.type: Easing.InQuad }
        }
        ScriptAction {
            script: {
                if (!win.shown) {
                    win.keepOpen = false
                    win.menuStack = []
                }
            }
        }
    }

    function pushSubmenu(entry) {
        win.rowsShown = false
        win.menuStack = win.menuStack.concat([{ handle: entry, title: entry.text || "SUBMENU" }])
        rowsTimer.restart()
    }

    function popSubmenu() {
        if (win.menuStack.length > 0) {
            win.rowsShown = false
            win.menuStack = win.menuStack.slice(0, win.menuStack.length - 1)
            rowsTimer.restart()
        } else {
            ShellState.closePanel()
        }
    }

    readonly property real menuWidth: 298
    readonly property real targetLeft: Math.max(16, Math.min(win.width - menuWidth - 20, ShellState.trayMenuX - menuWidth * 0.72))
    readonly property real maxListH: Math.min(440, win.height - 170)

    Item {
        id: overlay
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: win.popSubmenu()

        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.closePanel()
        }

        Item {
            id: popup
            x: win.targetLeft
            y: 86
            width: win.menuWidth
            height: Math.min(win.maxListH + 92, Math.max(132, menuList.contentHeight + 98))
            transform: Translate { y: win.popY }
            scale: win.popScale
            opacity: win.popOpacity
            transformOrigin: Item.TopRight

            MouseArea { anchors.fill: parent }

            PanelFrame {
                anchors.fill: parent
                padding: 14
                showRings: false
                animActive: false
                shadowSize: 7
                shadowColor: Theme.blue
                borderWidth: 3.5
                shadowSlideX: win.shadowX
                shadowSlideY: win.shadowY - win.popY

                // Header bar (cobalt blue with red/green Mania trim)
                Slant {
                    id: headBar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 32
                    slant: 9
                    fill: Theme.blue
                    borderColor: Theme.ink
                    borderWidth: 2
                    shadowVisible: false

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        CutoutText {
                            visible: win.menuStack.length > 0
                            text: "<"
                            color: Theme.gold
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 1.8
                            shadowX: 1; shadowY: 1; shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: 15
                            anchors.verticalCenter: parent.verticalCenter

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -6
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.popSubmenu()
                            }
                        }

                        CutoutText {
                            width: Math.max(80, parent.width - (win.menuStack.length > 0 ? 24 : 0))
                            text: win.currentTitle
                            uppercase: true
                            elide: Text.ElideRight
                            color: Theme.gold
                            bottomColor: Theme.goldDeep
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2
                            shadowX: 1.2; shadowY: 1.8; shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: 15
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -2
                        height: 4
                        Rectangle { width: parent.width * 0.5; height: 4; color: Theme.red }
                        Rectangle { width: parent.width * 0.5; height: 4; color: Theme.green }
                    }
                }

                ManiaScrollBar { flick: menuList }

                // Menu items with cohesive midnight-indigo fill + cobalt/crimson hover!
                ListView {
                    id: menuList
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: headBar.bottom
                    anchors.topMargin: 12
                    anchors.bottom: parent.bottom
                    clip: true
                    spacing: 7
                    boundsBehavior: Flickable.StopAtBounds
                    model: opener.children

                    delegate: Item {
                        id: rowItem
                        required property var modelData
                        required property int index
                        readonly property bool isSep: modelData ? !!modelData.isSeparator : false
                        readonly property bool isEnabled: modelData ? !!modelData.enabled : false
                        readonly property bool hasSub: modelData ? !!modelData.hasChildren : false
                        readonly property bool isChecked: modelData ? (modelData.checkState === Qt.Checked) : false
                        readonly property bool hovered: rm.containsMouse && isEnabled && !isSep

                        width: menuList.width
                        height: isSep ? 10 : 34
                        opacity: win.rowsShown ? 1.0 : 0.0
                        transform: Translate {
                            x: win.rowsShown ? (rowItem.hovered ? 3 : 0) : ((rowItem.index % 2 === 0 ? -1 : 1) * 32)
                            Behavior on x {
                                NumberAnimation {
                                    duration: 180 + Math.min(180, rowItem.index * 22)
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 1.2
                                }
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation { duration: 130 + Math.min(120, rowItem.index * 16) }
                        }

                        // Tri-color Mania separator
                        Row {
                            visible: rowItem.isSep
                            anchors.centerIn: parent
                            width: parent.width - 14
                            height: 3
                            Rectangle { width: parent.width * 0.40; height: 3; color: Theme.blue }
                            Rectangle { width: parent.width * 0.30; height: 3; color: Theme.red }
                            Rectangle { width: parent.width * 0.30; height: 3; color: Theme.green }
                        }

                        // Deep midnight-indigo slanted row -> vivid cobalt-blue with crimson under-bar on hover!
                        Slant {
                            visible: !rowItem.isSep
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            height: 30
                            slant: 9
                            fill: rowItem.hovered ? Theme.blue : Theme.surfaceDark
                            borderColor: rowItem.hovered ? Theme.gold : Theme.ink
                            borderWidth: rowItem.hovered ? 2 : 1.5
                            shadowVisible: rowItem.hovered
                            shadowColor: Theme.crimson
                            shadowX: 3.5
                            shadowY: 3.5
                            lift: rowItem.hovered ? 1.5 : 0
                            opacity: rowItem.isEnabled ? 1.0 : 0.45
                            padLeft: 10
                            padRight: 10

                            Row {
                                anchors.fill: parent
                                spacing: 8

                                Rectangle {
                                    visible: rowItem.isChecked
                                    width: 8; height: 8
                                    color: Theme.green
                                    border.color: Theme.ink
                                    border.width: 1.5
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                IconImage {
                                    visible: !!(rowItem.modelData && rowItem.modelData.icon && rowItem.modelData.icon.length > 0)
                                    source: rowItem.modelData && rowItem.modelData.icon ? rowItem.modelData.icon : ""
                                    implicitSize: 16
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    width: Math.max(40, parent.width - (rowItem.hasSub ? 20 : 0) - (rowItem.isChecked ? 16 : 0) - ((rowItem.modelData && rowItem.modelData.icon && rowItem.modelData.icon.length > 0) ? 24 : 0))
                                    text: rowItem.modelData && rowItem.modelData.text ? rowItem.modelData.text : ""
                                    elide: Text.ElideRight
                                    color: rowItem.hovered ? Theme.gold : Theme.white
                                    font.family: Theme.bodyFamily
                                    font.pixelSize: 13
                                    textFormat: Text.PlainText
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    visible: rowItem.hasSub
                                    text: ">"
                                    color: rowItem.hovered ? Theme.gold : Theme.cyan
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        MouseArea {
                            id: rm
                            anchors.fill: parent
                            enabled: !rowItem.isSep && rowItem.isEnabled
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!rowItem.modelData) return
                                if (rowItem.hasSub) {
                                    win.pushSubmenu(rowItem.modelData)
                                } else {
                                    try { rowItem.modelData.triggered() } catch (e) {}
                                    ShellState.closePanel()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
