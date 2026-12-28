import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Sonic Mania Notification Center drawer:
// Stores all received notifications persistently across reboots inside
// ~/.local/share/dotz/notifications.json until removed by the user.
// Smooth slide-in AND slide-out (card moves faster than its shadow), plus
// mouse swipe-to-dismiss on every saved card.
Item {
    id: win
    anchors.fill: parent
    readonly property ShellScreen screen: ShellState.screen ?? Quickshell.screens[0]
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "notifications"
    property bool entered: false
    property bool keepOpen: false
    property bool clearingAll: false
    property int clearToken: 0
    property string filterText: ""

    function clearAllAnimated() {
        if (win.clearingAll || Notifs.historyModel.count === 0) return
        win.clearingAll = true
        win.clearToken++
        clearAllTimer.interval = Math.min(Notifs.historyModel.count, 8) * 45 + 310
        clearAllTimer.restart()
    }

    Timer {
        id: clearAllTimer
        interval: 360
        onTriggered: {
            Notifs.clearHistory()
            win.clearingAll = false
        }
    }

    // Responsive sizing that preserves Mania proportions on every screen size
    readonly property real screenW: win.width > 0 ? win.width : (win.screen ? win.screen.width : 1280)
    readonly property real screenH: win.height > 0 ? win.height : (win.screen ? win.screen.height : 720)
    readonly property real sideMargin: Math.round(Math.max(10, Math.min(22, screenW * 0.016)))
    readonly property real bottomMargin: Math.round(Math.max(10, Math.min(24, screenH * 0.024)))
    readonly property real topMargin: Math.round(Math.max(76, Math.min(82, screenH * 0.072)))
    readonly property real drawerW: Math.round(Math.min(Math.max(460, Math.min(540, screenW * 0.26)), Math.max(220, screenW - sideMargin * 2)))
    readonly property real uiScale: Math.max(0.68, Math.min(1.06, Math.min(drawerW / 460, Math.max(260, screenH - topMargin - bottomMargin) / 560)))

    function imageSource(val) {
        if (!val) return ""
        if (val.indexOf("/") === 0) return "file://" + val
        if (val.indexOf("file:") === 0 || val.indexOf("image:") === 0) return val
        return Quickshell.iconPath(val, "")
    }

    function iconSource(name) {
        if (!name) return ""
        if (name.indexOf("/") === 0) return "file://" + name
        if (name.indexOf("file:") === 0 || name.indexOf("image:") === 0)
            return name
        return Quickshell.iconPath(name, "dialog-information")
    }

    function triggerOpen() {
        closeTimer.stop()
        win.keepOpen = true
        win.filterText = ""
        Notifs.markAllRead()
        win.entered = false
        enterTimer.restart()
        overlay.forceActiveFocus()
    }

    Component.onCompleted: {
        if (ShellState.panel === "notifications") win.triggerOpen()
    }

    Connections {
        target: ShellState
        function onPanelChanged() {
            if (ShellState.panel === "notifications") {
                win.triggerOpen()
            } else if (win.keepOpen) {
                enterTimer.stop()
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
        interval: 380
        onTriggered: {
            if (!win.shown) win.keepOpen = false
        }
    }

    Item {
        id: overlay
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: ShellState.closePanel()

        Rectangle {
            anchors.fill: parent
            color: Theme.dim
            opacity: win.entered ? 0.42 : 0
            Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.closePanel()
        }

        // Right-side drawer panel (slides faster than its black shadow on open AND close!)
        Item {
            id: panel
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.topMargin: win.topMargin
            anchors.bottomMargin: win.bottomMargin
            anchors.rightMargin: win.sideMargin
            width: win.drawerW

            transform: Translate {
                x: win.entered ? 0 : (win.drawerW + win.sideMargin + 64)
                Behavior on x {
                    enabled: !Config.reducedMotion
                    SpringAnimation { spring: 5.8; damping: 0.36; mass: 0.65 }
                }
            }

            MouseArea {
                anchors.fill: parent
            }

            PanelFrame {
                id: frame
                anchors.fill: parent
                padding: Math.round(Math.max(12, Math.min(22, 20 * win.uiScale)))
                borderWidth: win.uiScale < 0.8 ? 3 : 4
                shadowSize: Math.max(5, Math.round(8 * win.uiScale))
                animActive: win.shown
                shadowSlideX: win.entered ? 0 : 28
                shadowSlideY: win.entered ? 0 : 18
                shadowScale: win.entered ? 1.0 : 0.96
                Behavior on shadowSlideX {
                    SpringAnimation { spring: 3.0; damping: 0.40; mass: 1.10 }
                }
                Behavior on shadowSlideY {
                    SpringAnimation { spring: 3.0; damping: 0.40; mass: 1.10 }
                }
                Behavior on shadowScale {
                    SpringAnimation { spring: 3.1; damping: 0.40; mass: 1.05 }
                }

                // Header: centered when space permits, smoothly yields right beside BACK on narrow screens
                Item {
                    id: header
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: Math.round(70 * win.uiScale)

                    readonly property real gap: Math.round(12 * win.uiScale)
                    readonly property bool showBackLabel: width >= 275
                    readonly property real minTitleX: backBtn.x + backBtn.width + gap

                    BackBadge {
                        id: backBtn
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        badgeSize: Math.round(32 * win.uiScale)
                        labelSize: Math.round(16 * win.uiScale)
                        showLabel: header.showBackLabel
                        keyText: "B"
                        label: "BACK"
                        onClicked: ShellState.closePanel()
                    }

                    ManiaHeader {
                        id: alertsHeader
                        readonly property real availW: Math.max(100, header.width - header.minTitleX)
                        readonly property real centeredX: (header.width - width) / 2
                        x: Math.max(header.minTitleX, Math.min(centeredX, header.width - width))
                        anchors.verticalCenter: parent.verticalCenter
                        text: "ALERTS"
                        minRibbonWidth: 0
                        maxRibbonWidth: availW
                        fontSize: Math.round(28 * win.uiScale)
                        ribbonHeight: Math.round(34 * win.uiScale)
                        pointSize: Math.round(20 * win.uiScale)
                        trimThickness: Math.max(4, Math.round(6 * win.uiScale))
                        sidePadding: Math.round(22 * win.uiScale)
                        toothCount: 4
                    }
                }

                // Action strip
                Item {
                    id: actionRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: header.bottom
                    anchors.topMargin: Math.round(10 * win.uiScale)
                    height: Math.round(38 * win.uiScale)

                    Slant {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: countLbl.implicitWidth + Math.round(28 * win.uiScale)
                        height: Math.round(26 * win.uiScale)
                        slant: Math.round(8 * win.uiScale)
                        fill: Theme.ink
                        shadowVisible: false

                        CutoutText {
                            id: countLbl
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -2
                            text: Notifs.historyModel.count + " SAVED"
                            color: Theme.gold
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 1.8
                            shadowX: 1
                            shadowY: 1.5
                            shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: Math.max(10, Math.round(13 * win.uiScale))
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        ManiaButton {
                            text: Notifs.dnd ? "DND ON" : "DND OFF"
                            accent: Notifs.dnd
                            quiet: !Notifs.dnd
                            fontSize: Math.max(10, Math.round(12 * win.uiScale))
                            barHeight: Math.max(20, Math.round(24 * win.uiScale))
                            popRoom: Math.max(9, Math.round(12 * win.uiScale))
                            hPadding: Math.max(8, Math.round(10 * win.uiScale))
                            slant: Math.round(8 * win.uiScale)
                            shadowSize: 3
                            onClicked: Notifs.toggleDnd()
                        }

                        ManiaButton {
                            visible: Notifs.historyModel.count > 0 && !win.clearingAll
                            text: "CLEAR"
                            danger: true
                            fontSize: Math.max(10, Math.round(13 * win.uiScale))
                            barHeight: Math.max(20, Math.round(24 * win.uiScale))
                            popRoom: Math.max(9, Math.round(12 * win.uiScale))
                            hPadding: Math.max(8, Math.round(10 * win.uiScale))
                            slant: Math.round(8 * win.uiScale)
                            shadowSize: 3
                            onClicked: win.clearAllAnimated()
                        }
                    }
                }

                // Compact app/text filter bar
                Rectangle {
                    id: filterBar
                    visible: Notifs.historyModel.count > 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: actionRow.bottom
                    anchors.topMargin: 8
                    height: visible ? 28 : 0
                    color: Theme.ink
                    border.color: filterIn.activeFocus ? Theme.gold : Theme.blue
                    border.width: 1.5

                    TextInput {
                        id: filterIn
                        anchors.left: parent.left; anchors.leftMargin: 10
                        anchors.right: clearFilterBtn.visible ? clearFilterBtn.left : parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.white
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        clip: true
                        text: win.filterText
                        onTextChanged: win.filterText = text

                        Text {
                            visible: filterIn.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Filter by app or text..."
                            color: Theme.textPlaceholder
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                        }
                    }

                    Text {
                        id: clearFilterBtn
                        visible: win.filterText.length > 0
                        anchors.right: parent.right; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✕"
                        color: Theme.red
                        font.pixelSize: 11
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                            onClicked: { filterIn.text = ""; win.filterText = "" }
                        }
                    }
                }

                ManiaScrollBar { flick: list }

                // Scrollable saved notifications list (swipe right or click X to remove)
                ListView {
                    id: list
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: filterBar.visible ? filterBar.bottom : actionRow.bottom
                    anchors.topMargin: 12
                    anchors.bottom: parent.bottom
                    clip: true
                    spacing: 0
                    model: Notifs.historyModel
                    boundsBehavior: Flickable.StopAtBounds
                    header: Item { height: 28 }
                    footer: Item { height: 12 }

                    delegate: Item {
                        id: itemWrap
                        required property int index
                        required property int uid
                        required property string appName
                        required property string appIcon
                        required property string image
                        required property string summary
                        required property string body
                        required property int urgency
                        required property string timestamp

                        readonly property string imgUrl: win.imageSource(image)
                        readonly property string iconUrl: win.iconSource(appIcon)

                        readonly property bool urgent: urgency === 2
                        readonly property string _q: win.filterText.trim().toLowerCase()
                        readonly property bool matchesFilter: _q.length === 0
                            || appName.toLowerCase().indexOf(_q) >= 0
                            || summary.toLowerCase().indexOf(_q) >= 0
                            || body.toLowerCase().indexOf(_q) >= 0
                        visible: matchesFilter
                        property bool dragging: false
                        property bool exiting: false
                        property real dragOffset: 0
                        property real cardX: 0
                        property real shadowX: 0
                        property real cardOpacity: 1

                        width: list.width
                        height: matchesFilter ? (histCard.height + (win.filterText.length > 0 ? 20 : 32)) : 0

                        Behavior on cardX {
                            enabled: !itemWrap.dragging && !histExitAnim.running && !histSwipeExitAnim.running && !histClearAnim.running
                            SpringAnimation { spring: 6.2; damping: 0.36; mass: 0.65 }
                        }
                        Behavior on shadowX {
                            enabled: !histExitAnim.running && !histSwipeExitAnim.running && !histClearAnim.running
                            SpringAnimation { spring: 3.4; damping: 0.40; mass: 1.05 }
                        }

                        Connections {
                            target: win
                            function onClearTokenChanged() {
                                if (!win.clearingAll || itemWrap.exiting) return
                                itemWrap.exiting = true
                                itemWrap.dragging = false
                                histClearAnim.restart()
                            }
                        }

                        SequentialAnimation {
                            id: histClearAnim
                            PauseAnimation { duration: Math.max(0, Math.min(itemWrap.index, 8)) * 45 }
                            ParallelAnimation {
                                NumberAnimation { target: itemWrap; property: "cardX"; to: -10; duration: 70; easing.type: Easing.OutCubic }
                                NumberAnimation { target: itemWrap; property: "shadowX"; to: -4; duration: 80; easing.type: Easing.OutCubic }
                            }
                            ParallelAnimation {
                                NumberAnimation { target: itemWrap; property: "cardX"; to: list.width + 64; duration: 190; easing.type: Easing.InCubic }
                                NumberAnimation { target: itemWrap; property: "shadowX"; to: list.width + 24; duration: 240; easing.type: Easing.InCubic }
                                NumberAnimation { target: itemWrap; property: "cardOpacity"; to: 0; duration: 185; easing.type: Easing.InQuad }
                            }
                        }

                        function removeAnimated() {
                            if (itemWrap.exiting) return
                            itemWrap.exiting = true
                            itemWrap.dragging = false
                            histExitAnim.start()
                        }

                        function removeSwiped() {
                            if (itemWrap.exiting) return
                            itemWrap.exiting = true
                            itemWrap.dragging = false
                            histSwipeExitAnim.start()
                        }

                        // Seamless momentum exit directly from current dragged position (no snap back!)
                        SequentialAnimation {
                            id: histSwipeExitAnim
                            ParallelAnimation {
                                NumberAnimation { target: itemWrap; property: "cardX"; to: list.width + 64; duration: 185; easing.type: Easing.OutCubic }
                                NumberAnimation { target: itemWrap; property: "shadowX"; to: list.width + 28; duration: 240; easing.type: Easing.OutCubic }
                                NumberAnimation { target: itemWrap; property: "cardOpacity"; to: 0; duration: 185; easing.type: Easing.OutQuad }
                            }
                            ScriptAction {
                                script: Notifs.removeHistoryByUid(itemWrap.uid)
                            }
                        }

                        SequentialAnimation {
                            id: histExitAnim
                            ParallelAnimation {
                                NumberAnimation { target: itemWrap; property: "cardX"; to: -12; duration: 85; easing.type: Easing.OutCubic }
                                NumberAnimation { target: itemWrap; property: "shadowX"; to: -4; duration: 95; easing.type: Easing.OutCubic }
                            }
                            ParallelAnimation {
                                NumberAnimation { target: itemWrap; property: "cardX"; to: list.width + 48; duration: 200; easing.type: Easing.InCubic }
                                NumberAnimation { target: itemWrap; property: "shadowX"; to: list.width + 18; duration: 250; easing.type: Easing.InCubic }
                                NumberAnimation { target: itemWrap; property: "cardOpacity"; to: 0; duration: 210; easing.type: Easing.InQuad }
                            }
                            ScriptAction {
                                script: Notifs.removeHistoryByUid(itemWrap.uid)
                            }
                        }

                        // Trailing crimson/red shadow
                        Slant {
                            x: itemWrap.shadowX + 5
                            width: itemWrap.width - 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: -5
                            height: histCard.height
                            slant: 14
                            fill: itemWrap.urgent ? Theme.red : Theme.crimson
                            shadowVisible: false
                            opacity: itemWrap.exiting ? itemWrap.cardOpacity : Math.max(0.25, 1 - Math.max(0, itemWrap.cardX) / 240)
                        }

                        Slant {
                            id: histCard
                            x: itemWrap.cardX
                            width: itemWrap.width - 10
                            anchors.bottom: parent.bottom
                            height: histCol.implicitHeight + 28
                            slant: 14
                            fill: Theme.ink
                            shadowVisible: false
                            opacity: itemWrap.exiting ? itemWrap.cardOpacity : Math.max(0.25, 1 - Math.max(0, itemWrap.cardX) / 240)
                            padLeft: 14
                            padRight: 12
                            padTop: 14
                            padBottom: 12

                            // Swipe right horizontally to delete (yAxis disabled so vertical scrolling works!)
                            HoverHandler {
                                cursorShape: itemWrap.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            }
                            DragHandler {
                                target: null
                                xAxis.enabled: true
                                yAxis.enabled: false
                                acceptedButtons: Qt.LeftButton
                                onActiveChanged: {
                                    if (itemWrap.exiting) return
                                    if (active) {
                                        itemWrap.dragging = true
                                        itemWrap.dragOffset = 0
                                    } else {
                                        itemWrap.dragging = false
                                        if (itemWrap.dragOffset >= 85) {
                                            itemWrap.removeSwiped()
                                        } else {
                                            itemWrap.cardX = 0
                                            itemWrap.shadowX = 0
                                        }
                                    }
                                }
                                onTranslationChanged: {
                                    if (!active || itemWrap.exiting) return
                                    const raw = translation.x
                                    const dx = raw >= 0 ? raw : raw * 0.25
                                    itemWrap.dragOffset = dx
                                    itemWrap.cardX = dx
                                    itemWrap.shadowX = dx * 0.72
                                }
                            }

                            // Protruding app tag (bounded so long names never collide with timestamp/close)
                            Slant {
                                id: histAppTag
                                x: 4
                                y: -26
                                width: Math.min(histApp.implicitWidth + 24, Math.max(68, histCard.width - 76))
                                height: 20
                                slant: 6
                                fill: itemWrap.urgent ? Theme.red : Theme.blue
                                borderColor: Theme.ink
                                borderWidth: 1.5
                                shadowVisible: false

                                CutoutText {
                                    id: histApp
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -2
                                    width: Math.min(implicitWidth, histAppTag.width - 18)
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    text: itemWrap.appName.length > 0 ? itemWrap.appName : "NOTICE"
                                    uppercase: true
                                    color: Theme.gold
                                    outlineColor: Theme.ink
                                    shadowColor: Theme.ink
                                    outlineWidth: 1.5
                                    shadowX: 1
                                    shadowY: 1
                                    shadowSteps: 1
                                    font.family: Theme.logoFamily
                                    font.pixelSize: 12
                                }
                            }

                            // Compact copy notification text button
                            Rectangle {
                                id: copyAppBtn
                                anchors.right: muteAppBtn.left
                                anchors.rightMargin: 6
                                anchors.top: parent.top
                                anchors.topMargin: -6
                                width: copyLbl.implicitWidth + 10
                                height: 18
                                radius: 4
                                color: copyMouse.containsMouse ? Theme.blue : Theme.tagFill
                                border.color: Theme.ink
                                border.width: 1.5

                                Text {
                                    id: copyLbl
                                    anchors.centerIn: parent
                                    text: "COPY"
                                    color: Theme.white
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                MouseArea {
                                    id: copyMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const payload = itemWrap.summary + (itemWrap.body ? ("\n" + itemWrap.body) : "")
                                        Clipboard.copyText(payload, "NOTIFICATION", false)
                                    }
                                }
                            }

                            // Per-app mute toggle button
                            Rectangle {
                                id: muteAppBtn
                                readonly property bool appMuted: Notifs.isAppMuted(itemWrap.appName)
                                anchors.right: tsText.left
                                anchors.rightMargin: 6
                                anchors.top: parent.top
                                anchors.topMargin: -6
                                width: muteLbl.implicitWidth + 10
                                height: 18
                                radius: 4
                                color: muteAppBtn.appMuted ? Theme.red : (muteMouse.containsMouse ? Theme.blue : Theme.tagFill)
                                border.color: Theme.ink
                                border.width: 1.5

                                Text {
                                    id: muteLbl
                                    anchors.centerIn: parent
                                    text: muteAppBtn.appMuted ? "MUTED" : "MUTE"
                                    color: Theme.white
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                MouseArea {
                                    id: muteMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notifs.toggleMuteApp(itemWrap.appName)
                                }
                            }

                            // Timestamp
                            Text {
                                id: tsText
                                anchors.right: delBtn.left
                                anchors.rightMargin: 8
                                anchors.top: parent.top
                                anchors.topMargin: -4
                                text: itemWrap.timestamp
                                color: Theme.muted
                                font.family: Theme.monoFamily
                                font.pixelSize: 11
                            }

                            // Delete single entry with slide-out animation
                            Rectangle {
                                id: delBtn
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.topMargin: -6
                                width: 20
                                height: 20
                                radius: 10
                                color: delMouse.containsMouse ? Theme.gold : Theme.red
                                border.color: Theme.ink
                                border.width: 2

                                Text {
                                    anchors.centerIn: parent
                                    text: "X"
                                    color: Theme.ink
                                    font.family: Theme.displayFamily
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    id: delMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: itemWrap.removeAnimated()
                                }
                            }

                            // Real notification image (avatar/art/thumb) -> appIcon fallback -> ring
                            ClippingRectangle {
                                id: histImgBadge
                                visible: histImg.status === Image.Ready
                                x: 0
                                y: 2
                                width: 32
                                height: 32
                                radius: 4
                                color: Theme.ink
                                border.color: Theme.ink
                                border.width: 2
                                contentInsideBorder: true

                                Image {
                                    id: histImg
                                    anchors.fill: parent
                                    source: itemWrap.imgUrl
                                    sourceSize.width: 96
                                    sourceSize.height: 96
                                    fillMode: Image.PreserveAspectCrop
                                    smooth: true
                                    mipmap: true
                                    asynchronous: true
                                    cache: false
                                }
                            }
                            IconImage {
                                visible: !histImgBadge.visible && itemWrap.iconUrl.length > 0
                                x: 2
                                y: 4
                                source: itemWrap.iconUrl
                                implicitSize: 28
                            }
                            PixelIcon {
                                visible: !histImgBadge.visible && itemWrap.iconUrl.length === 0
                                x: 2
                                y: 4
                                kind: "ring"
                                size: 28
                                color: Theme.gold
                                accentColor: Theme.goldDeep
                            }

                            Column {
                                id: histCol
                                anchors.left: parent.left
                                anchors.leftMargin: 42
                                anchors.right: parent.right
                                anchors.rightMargin: 28
                                anchors.top: parent.top
                                anchors.topMargin: 2
                                spacing: 3

                                Text {
                                    width: Math.max(40, parent.width - tsText.width - muteAppBtn.width - copyAppBtn.width - 22)
                                    text: itemWrap.summary
                                    elide: Text.ElideRight
                                    color: Theme.white
                                    font.family: Theme.displayFamily
                                    font.pixelSize: Math.max(13, Math.round(16 * win.uiScale))
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    visible: text.length > 0
                                    width: parent.width
                                    text: itemWrap.body
                                    color: Theme.muted
                                    font.family: Theme.bodyFamily
                                    font.pixelSize: Math.max(11, Math.round(13 * win.uiScale))
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                            }
                        }
                    }
                }

                // Empty state
                Column {
                    anchors.centerIn: list
                    visible: Notifs.historyModel.count === 0
                    spacing: Math.round(12 * win.uiScale)

                    PixelIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        kind: "bell"
                        size: Math.round(52 * win.uiScale)
                        color: Theme.gold
                        accentColor: Theme.goldDeep
                    }
                    CutoutText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "ALL CLEAR"
                        color: Theme.gold
                        bottomColor: Theme.goldDeep
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 2.8
                        shadowX: 2
                        shadowY: 3
                        shadowSteps: 2
                        font.family: Theme.logoFamily
                        font.pixelSize: Math.max(18, Math.round(26 * win.uiScale))
                    }
                    CutoutText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "NO SAVED ALERTS"
                        color: Theme.white
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 2
                        shadowX: 1.5
                        shadowY: 2
                        shadowSteps: 1
                        font.family: Theme.monoFamily
                        font.pixelSize: Math.max(10, Math.round(13 * win.uiScale))
                    }
                }
            }
        }
    }
}
