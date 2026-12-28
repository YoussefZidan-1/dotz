import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// 100% custom Sonic Mania System Tray Menu:
// - Cohesive Mania palette with smooth live theme support
// - Keeps EVERY parent QsMenuOpener alive while browsing submenus (nm-applet,
//   Bluetooth, VPN, etc.) so child QsMenuEntry handles never get destroyed
//   and async DBusMenu submenus populate reliably!
// - Expressive Notification-style wind-up recoil + whip-slide exit with trailing shadow.
// - Staggered per-row cascade on open & submenu navigation.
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

    // Nested menu stack (root = depth 0; submenus = 1..N)
    // Keeping stackDepth separate ensures Repeater keeps ancestor QsMenuOpeners alive!
    property int stackDepth: 0
    property var submenuHandles: []
    property var submenuTitles: []
    property real activeContentH: 120
    property bool subLoading: false

    readonly property string currentTitle: (stackDepth > 0 && stackDepth <= submenuTitles.length)
        ? submenuTitles[stackDepth - 1]
        : ShellState.trayMenuTitle

    function resetStack() {
        win.stackDepth = 0
        win.submenuHandles = []
        win.submenuTitles = []
        win.subLoading = false
    }

    function triggerOpen() {
        exitAnim.stop()
        win.resetStack()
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
                loadTimer.stop()
                win.rowsShown = false
                win.subLoading = false
                exitAnim.restart()
            }
        }
        function onTrayMenuHandleChanged() {
            if (ShellState.panel === "trayMenu") {
                win.resetStack()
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

    Timer {
        id: loadTimer
        interval: 900
        onTriggered: win.subLoading = false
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
                    win.resetStack()
                }
            }
        }
    }

    function cleanLabel(s) {
        return String(s || "").replace(/&(.)/g, "$1")
    }

    function pushSubmenu(entry) {
        if (!entry) return
        win.rowsShown = false
        win.subLoading = true
        loadTimer.restart()
        // Populate arrays BEFORE incrementing stackDepth so the new QsMenuOpener
        // receives a valid handle immediately while ancestor openers stay alive!
        const nextHandles = win.submenuHandles.slice(0, win.stackDepth)
        const nextTitles = win.submenuTitles.slice(0, win.stackDepth)
        nextHandles.push(entry)
        nextTitles.push(win.cleanLabel(entry.text || "SUBMENU"))
        win.submenuHandles = nextHandles
        win.submenuTitles = nextTitles
        win.stackDepth = nextHandles.length
        rowsTimer.restart()
    }

    function popSubmenu() {
        if (win.stackDepth > 0) {
            win.rowsShown = false
            loadTimer.stop()
            win.subLoading = false
            const nextDepth = win.stackDepth - 1
            win.stackDepth = nextDepth
            win.submenuHandles = win.submenuHandles.slice(0, nextDepth)
            win.submenuTitles = win.submenuTitles.slice(0, nextDepth)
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
            readonly property real popupH: Math.min(win.maxListH + 92, Math.max(132, win.activeContentH + 98))
            readonly property bool flipUp: (86 + popupH) > (win.height - 12)
            y: flipUp ? Math.max(12, win.height - popupH - 12) : 86
            width: win.menuWidth
            height: popupH
            transform: Translate { y: win.popY }
            scale: win.popScale
            opacity: win.popOpacity
            transformOrigin: flipUp ? Item.BottomRight : Item.TopRight

            Behavior on height {
                enabled: !Config.reducedMotion
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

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

                // Header bar (cobalt blue with red/green Mania trim + clickable back arrow)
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
                            visible: win.stackDepth > 0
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
                                anchors.margins: -8
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.popSubmenu()
                            }
                        }

                        CutoutText {
                            width: Math.max(80, parent.width - (win.stackDepth > 0 ? 24 : 0))
                            text: win.cleanLabel(win.currentTitle)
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

                // Stacked per-level menu pages so EVERY ancestor QsMenuOpener stays alive!
                Item {
                    id: pagesArea
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: headBar.bottom
                    anchors.topMargin: 12
                    anchors.bottom: parent.bottom

                    Repeater {
                        model: win.keepOpen ? (win.stackDepth + 1) : 0

                        Item {
                            id: lvlPage
                            required property int index
                            readonly property bool isTop: index === win.stackDepth
                            readonly property var handle: index === 0
                                ? ShellState.trayMenuHandle
                                : (index - 1 < win.submenuHandles.length ? win.submenuHandles[index - 1] : null)

                            anchors.fill: parent
                            visible: isTop

                            // Dedicated opener per level — never unbound while child menus are open!
                            QsMenuOpener {
                                id: lvlOpener
                                menu: lvlPage.handle
                            }

                            readonly property int itemCount: menuList.count
                            onItemCountChanged: {
                                if (lvlPage.isTop && itemCount > 0) {
                                    loadTimer.stop()
                                    win.subLoading = false
                                }
                                if (lvlPage.isTop) win.activeContentH = Math.max(48, menuList.contentHeight)
                            }
                            onIsTopChanged: {
                                if (lvlPage.isTop) {
                                    win.activeContentH = Math.max(48, menuList.contentHeight)
                                    if (menuList.count > 0) {
                                        loadTimer.stop()
                                        win.subLoading = false
                                    }
                                }
                            }

                            ManiaScrollBar { flick: menuList }

                            // Loading / empty state for async DBusMenu submenus (e.g. nm-applet Wi-Fi list)
                            Text {
                                anchors.centerIn: parent
                                visible: menuList.count === 0
                                text: win.subLoading ? "LOADING..." : "NO ITEMS"
                                color: Theme.textSub
                                font.family: Theme.monoFamily
                                font.pixelSize: 11
                            }

                            ListView {
                                id: menuList
                                anchors.fill: parent
                                clip: true
                                spacing: 7
                                boundsBehavior: Flickable.StopAtBounds
                                model: lvlOpener.children
                                onContentHeightChanged: {
                                    if (lvlPage.isTop) {
                                        win.activeContentH = Math.max(48, contentHeight)
                                        if (contentHeight > 0) win.subLoading = false
                                    }
                                }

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
                                            enabled: !Config.reducedMotion
                                            NumberAnimation {
                                                duration: 180 + Math.min(180, rowItem.index * 22)
                                                easing.type: Easing.OutBack
                                                easing.overshoot: 1.2
                                            }
                                        }
                                    }
                                    Behavior on opacity {
                                        enabled: !Config.reducedMotion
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

                                    // Midnight-indigo slanted row -> cobalt-blue with crimson under-bar on hover!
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
                                                radius: (rowItem.modelData && rowItem.modelData.buttonType === QsMenuButtonType.RadioButton) ? 4 : 0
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
                                                text: rowItem.modelData && rowItem.modelData.text ? win.cleanLabel(rowItem.modelData.text) : ""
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
        }
    }
}
