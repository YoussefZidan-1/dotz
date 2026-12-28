import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Authentic Sonic Mania notification toasts:
// Backed by Notifs.activeModel (ListModel) so dismissing one toast NEVER
// recreates or replays surviving toasts! Countdown uses a real Timer so
// hovering pauses cleanly and exiting happens exactly once.
Item {
    id: win

    width: Config.notifWidth
    height: Math.max(0, column.implicitHeight + 28)
    visible: Notifs.activeModel.count > 0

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

    Column {
        id: column
        width: win.width
        spacing: 22
        topPadding: 14

        Repeater {
            model: Notifs.activeModel
            delegate: Item {
                id: toast
                required property int uid
                required property bool isMock
                required property string appName
                required property string appIcon
                required property string image
                required property string summary
                required property string body
                required property int urgency
                required property int expireMs

                readonly property bool urgent: urgency === 2
                readonly property color accent: urgent ? Theme.red : Theme.crimson
                readonly property string imgUrl: win.imageSource(image)
                readonly property string iconUrl: win.iconSource(appIcon)
                readonly property var actionList: Notifs.actionsFor(uid)

                property real remainingMs: Math.max(1500, expireMs)
                onSummaryChanged: if (!exiting) remainingMs = Math.max(1500, expireMs)
                onBodyChanged: if (!exiting) remainingMs = Math.max(1500, expireMs)
                onExpireMsChanged: if (!exiting) remainingMs = Math.max(1500, expireMs)
                readonly property real ttl: Math.max(0, Math.min(1, remainingMs / Math.max(1500, expireMs)))
                property bool exiting: false
                property bool exitExpire: false
                property bool dragging: false
                property real dragStartX: 0
                property real dragOffset: 0
                property real cardX: 96
                property real shadowX: 130
                property real cardOpacity: 0
                property real cardScale: 0.92

                width: column.width
                height: card.height + 16
                transformOrigin: Item.Right

                // Smooth drag release spring-back
                Behavior on cardX {
                    enabled: !Config.reducedMotion && (!toast.dragging && !enterAnim.running && !exitAnim.running && !swipeExitAnim.running)
                    SpringAnimation { spring: 6.2; damping: 0.36; mass: 0.65 }
                }
                Behavior on shadowX {
                    enabled: !Config.reducedMotion && (!enterAnim.running && !exitAnim.running && !swipeExitAnim.running)
                    SpringAnimation { spring: 3.4; damping: 0.40; mass: 1.05 }
                }

                function triggerExit(isExpire) {
                    if (toast.exiting) return
                    toast.exiting = true
                    toast.dragging = false
                    toast.exitExpire = isExpire
                    ttlTimer.stop()
                    exitAnim.start()
                }

                // Seamless continuation from the current dragged X position — zero snap back!
                function triggerSwipeExit() {
                    if (toast.exiting) return
                    toast.exiting = true
                    toast.dragging = false
                    toast.exitExpire = false
                    ttlTimer.stop()
                    swipeExitAnim.start()
                }

                Component.onCompleted: {
                    enterAnim.start()
                    ttlTimer.start()
                }

                // Pauses cleanly on hover or drag without resetting remainingMs!
                Timer {
                    id: ttlTimer
                    interval: 50
                    repeat: true
                    running: !hoverArea.containsMouse && !toast.dragging && !toast.exiting
                    onTriggered: {
                        toast.remainingMs = Math.max(0, toast.remainingMs - 50)
                        if (toast.remainingMs <= 0) {
                            toast.triggerExit(true)
                        }
                    }
                }

                // Expressive parallax entrance: card snaps in FAST, shadow trails slightly behind!
                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation {
                        target: toast
                        property: "cardOpacity"
                        from: 0; to: 1
                        duration: 150
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: toast
                        property: "cardX"
                        from: 96; to: 0
                        duration: 280
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.35
                    }
                    NumberAnimation {
                        target: toast
                        property: "shadowX"
                        from: 130; to: 0
                        duration: 380
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.15
                    }
                    NumberAnimation {
                        target: toast
                        property: "cardScale"
                        from: 0.92; to: 1.0
                        duration: 260
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.25
                    }
                }

                // Seamless momentum exit directly from current dragged position (no recoil back!)
                SequentialAnimation {
                    id: swipeExitAnim
                    ParallelAnimation {
                        NumberAnimation {
                            target: toast
                            property: "cardX"
                            to: win.width + 80
                            duration: 190
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: toast
                            property: "shadowX"
                            to: win.width + 44
                            duration: 245
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: toast
                            property: "cardOpacity"
                            to: 0
                            duration: 190
                            easing.type: Easing.OutQuad
                        }
                    }
                    ScriptAction {
                        script: Notifs.dismiss(toast.uid, toast.isMock)
                    }
                }

                // Expressive wind-up anticipation + fast whip slide-out exit (shadow trails!)
                SequentialAnimation {
                    id: exitAnim
                    ParallelAnimation {
                        NumberAnimation {
                            target: toast
                            property: "cardX"
                            to: -16
                            duration: 105
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: toast
                            property: "shadowX"
                            to: -6
                            duration: 120
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: toast
                            property: "cardScale"
                            to: 1.03
                            duration: 105
                            easing.type: Easing.OutCubic
                        }
                    }
                    ParallelAnimation {
                        NumberAnimation {
                            target: toast
                            property: "cardX"
                            to: win.width + 64
                            duration: 220
                            easing.type: Easing.InCubic
                        }
                        NumberAnimation {
                            target: toast
                            property: "shadowX"
                            to: win.width + 28
                            duration: 285
                            easing.type: Easing.InCubic
                        }
                        NumberAnimation {
                            target: toast
                            property: "cardScale"
                            to: 0.93
                            duration: 220
                            easing.type: Easing.InCubic
                        }
                        NumberAnimation {
                            target: toast
                            property: "cardOpacity"
                            to: 0
                            duration: 230
                            easing.type: Easing.InQuad
                        }
                    }
                    ScriptAction {
                        script: {
                            if (toast.exitExpire) Notifs.expire(toast.uid, toast.isMock)
                            else Notifs.dismiss(toast.uid, toast.isMock)
                        }
                    }
                }

                // Trailing crimson/red parallel offset shadow (moves SLOWER than card!)
                Slant {
                    x: toast.shadowX + 6
                    width: column.width - 20
                    anchors.bottom: parent.bottom
                    height: card.height
                    slant: 18
                    fill: toast.accent
                    shadowVisible: false
                    opacity: toast.exiting ? toast.cardOpacity : Math.max(0.25, toast.cardOpacity - Math.max(0, toast.cardX) / 260)
                    scale: toast.cardScale
                    transformOrigin: Item.Right
                }

                // Golden-yellow Mania card (moves FASTER than its shadow!)
                Slant {
                    id: card
                    x: toast.cardX
                    width: column.width - 20
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    height: col.implicitHeight + 48
                    slant: 18
                    fill: Theme.canvas
                    borderColor: Theme.ink
                    borderWidth: 3.5
                    shadowVisible: false
                    opacity: toast.exiting ? toast.cardOpacity : Math.max(0.25, toast.cardOpacity - Math.max(0, toast.cardX) / 260)
                    scale: toast.cardScale
                    transformOrigin: Item.Right
                    padLeft: 18
                    padRight: 14
                    padTop: 22
                    padBottom: 14

                    // Hover to pause timer + mouse drag horizontally to swipe-dismiss!
                    MouseArea {
                        id: hoverArea
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        acceptedButtons: Qt.LeftButton
                        cursorShape: toast.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                        onPressed: (m) => {
                            if (toast.exiting) return
                            toast.dragging = true
                            toast.dragStartX = mapToItem(toast, m.x, m.y).x
                            toast.dragOffset = 0
                        }
                        onPositionChanged: (m) => {
                            if (!toast.dragging || toast.exiting) return
                            const curX = mapToItem(toast, m.x, m.y).x
                            const raw = curX - toast.dragStartX
                            // Free slide right, gentle resistance left
                            const dx = raw >= 0 ? raw : raw * 0.25
                            toast.dragOffset = dx
                            toast.cardX = dx
                            toast.shadowX = dx * 0.72
                        }
                        onReleased: {
                            if (!toast.dragging) return
                            toast.dragging = false
                            if (toast.dragOffset >= 90) {
                                toast.triggerSwipeExit()
                            } else {
                                toast.cardX = 0
                                toast.shadowX = 0
                            }
                        }
                        onCanceled: {
                            toast.dragging = false
                            if (!toast.exiting) {
                                toast.cardX = 0
                                toast.shadowX = 0
                            }
                        }
                    }

                    // Protruding cobalt-blue app name header badge
                    Slant {
                        x: 6
                        y: -36
                        width: appLabel.implicitWidth + 30
                        height: 24
                        slant: 8
                        fill: toast.urgent ? Theme.red : Theme.blue
                        borderColor: Theme.ink
                        borderWidth: 2
                        shadowVisible: false

                        CutoutText {
                            id: appLabel
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -3
                            text: toast.appName.length > 0 ? toast.appName : "NOTICE"
                            uppercase: true
                            color: Theme.gold
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2
                            shadowX: 1
                            shadowY: 1.5
                            shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: 14
                            font.letterSpacing: 1
                        }
                    }

                    // Prefer actual notification image (avatar / album art / thumbnail)
                    // over generic app icon; fall back cleanly to appIcon, then ring.
                    ClippingRectangle {
                        id: imgBadge
                        visible: toastImg.status === Image.Ready
                        x: 0
                        y: 0
                        width: 36
                        height: 36
                        radius: 4
                        color: Theme.ink
                        border.color: Theme.ink
                        border.width: 2
                        contentInsideBorder: true

                        Image {
                            id: toastImg
                            anchors.fill: parent
                            source: toast.imgUrl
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
                        visible: !imgBadge.visible && toast.iconUrl.length > 0
                        x: 2
                        y: 2
                        source: toast.iconUrl
                        implicitSize: 32
                    }
                    PixelIcon {
                        visible: !imgBadge.visible && toast.iconUrl.length === 0
                        x: 2
                        y: 2
                        kind: "ring"
                        size: 32
                        color: Theme.gold
                        accentColor: Theme.goldDeep
                    }

                    Column {
                        id: col
                        anchors.left: parent.left
                        anchors.leftMargin: 46
                        anchors.right: parent.right
                        anchors.rightMargin: 28
                        anchors.top: parent.top
                        spacing: 4

                        Text {
                            width: parent.width
                            text: toast.summary
                            elide: Text.ElideRight
                            font.family: Theme.displayFamily
                            font.pixelSize: 18
                            font.weight: Theme.weightHeavy
                            color: Theme.textOnCanvas
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: text.length > 0
                            width: parent.width
                            text: toast.body
                            color: Theme.textBody
                            font.family: Theme.bodyFamily
                            font.pixelSize: 14
                            font.weight: Theme.weightBold
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Row {
                            visible: toast.actionList.length > 0
                            spacing: 10
                            topPadding: 8

                            Repeater {
                                model: toast.actionList
                                ManiaButton {
                                    required property var modelData
                                    text: modelData.text
                                    quiet: true
                                    fontSize: 13
                                    barHeight: 24
                                    popRoom: 12
                                    hPadding: 10
                                    slant: 7
                                    shadowSize: 3
                                    onClicked: {
                                        if (!toast.isMock) {
                                            const n = Notifs.liveMap[toast.uid]
                                            if (n && n.actions && n.actions[modelData.idx]) {
                                                try { n.actions[modelData.idx].invoke() } catch (e) {}
                                            }
                                        }
                                        toast.triggerExit(false)
                                    }
                                }
                            }
                        }
                    }

                    // Red circle close badge
                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: -4
                        anchors.topMargin: -34
                        width: 26
                        height: 26
                        radius: 13
                        color: closeMouse.containsMouse ? Theme.gold : Theme.red
                        border.color: Theme.ink
                        border.width: 2.5

                        Text {
                            anchors.centerIn: parent
                            text: "X"
                            color: Theme.ink
                            font.family: Theme.displayFamily
                            font.pixelSize: 13
                            font.weight: Theme.weightHeavy
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: toast.triggerExit(false)
                        }
                    }

                    // Hard flat TTL progress bar along bottom edge
                    Item {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -10
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        height: 5

                        Rectangle {
                            anchors.fill: parent
                            color: Theme.ink
                        }
                        Rectangle {
                            width: parent.width * toast.ttl
                            height: parent.height
                            color: toast.urgent ? Theme.red : Theme.green
                        }
                    }
                }
            }
        }
    }
}
