import QtQuick
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Custom Sonic Mania Clocks, Alarm Clock & Time Attack Stopwatch view:
// - Left: Hero Clock (12h/24h, seconds toggle, 3 color themes) + compact World Clocks
// - Right: Custom Alarm Clock (pick hour/minute + label, persistent across reboots,
//   rings with real pw-play chime + expressive AlarmRing popup) + Time Attack stopwatch
Item {
    id: root

    property real framePadding: 26
    property int token: 0
    property int dir: 1
    property bool active: false
    readonly property date nowDate: Time.now

    // Custom alarm picker state (defaults to +5 min from now for quick testing)
    property int pickHour: {
        const d = new Date()
        return (d.getHours() + (d.getMinutes() + 5 >= 60 ? 1 : 0)) % 24
    }
    property int pickMin: ((new Date().getMinutes() + 5) % 60)

    // Shared stopwatch state lives in Pomodoro singleton so tab/close never resets it.
    readonly property bool swRunning: Pomodoro.swRunning
    property real swNowMs: Date.now()
    readonly property real swElapsedMs: Pomodoro.swRunning
        ? Math.max(0, Pomodoro.swBaseMs + (swNowMs - Pomodoro.swStartMs))
        : Pomodoro.swElapsedMs
    readonly property var laps: Pomodoro.swLaps

    readonly property bool compact: height < 480
    readonly property color heroTop: Time.heroTop
    readonly property color heroBot: Time.heroBot
    readonly property real leftW: Math.round(width * 0.42)

    function pad2(n) {
        return n < 10 ? "0" + n : String(n)
    }

    function fmtZone(tz) {
        try {
            const parts = new Intl.DateTimeFormat("en-GB", {
                timeZone: tz,
                hour: "2-digit",
                minute: "2-digit",
                hour12: !Time.use24h
            }).format(nowDate)
            return parts.toUpperCase()
        } catch (e) {
            return pad2(nowDate.getUTCHours()) + ":" + pad2(nowDate.getUTCMinutes())
        }
    }

    function fmtLocal() {
        let h = nowDate.getHours()
        const m = nowDate.getMinutes()
        const s = nowDate.getSeconds()
        let suf = ""
        if (!Time.use24h) {
            suf = h >= 12 ? " PM" : " AM"
            h = h % 12 || 12
        }
        return pad2(h) + ":" + pad2(m) + (Time.showSec ? (":" + pad2(s)) : "") + suf
    }

    function fmtSw(ms) {
        const total = Math.max(0, Math.floor(ms))
        const cs = Math.floor((total % 1000) / 10)
        const sec = Math.floor(total / 1000) % 60
        const min = Math.floor(total / 60000)
        return pad2(min) + ":" + pad2(sec) + "." + pad2(cs)
    }

    Timer {
        interval: 50
        repeat: true
        running: root.visible && Pomodoro.swRunning
        onTriggered: root.swNowMs = Date.now()
    }

    // Left: Custom Hero Clock + compact World Clocks inside starry SpaceViewport
    ManiaSlideItem {
        x: -root.framePadding + 3
        y: 0
        width: root.leftW + root.framePadding
        height: root.height
        token: root.token; dir: root.dir; active: root.active
        delay: 0; duration: 240; distance: 84

        SpaceViewport {
            anchors.fill: parent
            cut: 84
            padding: root.compact ? 18 : 22

            Column {
                width: parent.width - 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.compact ? 12 : 16

                CutoutText {
                    text: "CUSTOM CLOCK"
                    color: Theme.cyan
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2.2
                    shadowX: 1.5
                    shadowY: 2
                    shadowSteps: 1
                    font.family: Theme.logoFamily
                    font.pixelSize: 16
                    font.letterSpacing: 1.6
                }

                CutoutText {
                    text: root.fmtLocal()
                    color: root.heroTop
                    bottomColor: root.heroBot
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 3.4
                    shadowX: 3
                    shadowY: 4
                    shadowSteps: 2
                    font.family: Theme.titleFamily
                    font.pixelSize: root.compact ? (Time.showSec ? 38 : 48) : (Time.showSec ? 44 : 56)
                    font.letterSpacing: 1.5
                }

                CutoutText {
                    text: Qt.formatDate(root.nowDate, "dddd, MMM d yyyy").toUpperCase()
                    color: Theme.white
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2
                    shadowX: 1.5
                    shadowY: 2
                    shadowSteps: 1
                    font.family: Theme.monoFamily
                    font.pixelSize: 12
                }

                Row {
                    spacing: 8

                    ManiaButton {
                        text: Time.use24h ? "24H" : "12H"
                        accent: true
                        fontSize: 12
                        barHeight: 24
                        popRoom: 10
                        minWidth: 60
                        slant: 7
                        shadowSize: 3
                        onClicked: Time.toggle24h()
                    }
                    ManiaButton {
                        text: Time.showSec ? "SEC ON" : "SEC OFF"
                        quiet: true
                        fontSize: 12
                        barHeight: 24
                        popRoom: 10
                        minWidth: 80
                        slant: 7
                        shadowSize: 3
                        onClicked: Time.toggleSec()
                    }
                    ManiaButton {
                        text: Time.styleIdx === 0 ? "GOLD" : (Time.styleIdx === 1 ? "CYAN" : "RED")
                        quiet: true
                        fontSize: 12
                        barHeight: 24
                        popRoom: 10
                        minWidth: 68
                        slant: 7
                        shadowSize: 3
                        onClicked: Time.cycleStyle()
                    }
                }

                // Compact World clocks 2x2 grid integrated cleanly on the left
                Item { width: 1; height: root.compact ? 4 : 8 }

                Grid {
                    width: parent.width
                    columns: 2
                    rowSpacing: 8
                    columnSpacing: 10
                    readonly property real cw: Math.floor((width - columnSpacing) / 2)

                    Repeater {
                        model: [
                            { label: "UTC",      tz: "UTC",              col: Theme.cyan },
                            { label: "LONDON",   tz: "Europe/London",    col: Theme.green },
                            { label: "NEW YORK", tz: "America/New_York", col: Theme.gold },
                            { label: "TOKYO",    tz: "Asia/Tokyo",       col: Theme.red }
                        ]

                        Slant {
                            required property var modelData
                            width: parent.cw
                            height: root.compact ? 42 : 48
                            slant: 10
                            fill: Theme.ink
                            borderColor: modelData.col
                            borderWidth: 2
                            shadowVisible: false
                            padLeft: 8
                            padRight: 8

                            Column {
                                anchors.centerIn: parent
                                spacing: 1

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.label
                                    color: modelData.col
                                    font.family: Theme.logoFamily
                                    font.pixelSize: 10
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.fmtZone(modelData.tz)
                                    color: Theme.white
                                    font.family: Theme.monoFamily
                                    font.pixelSize: root.compact ? 13 : 15
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Right: Custom Alarm Clock card + Time Attack Stopwatch (staggered slides!)
    Column {
        x: root.leftW + 24
        anchors.verticalCenter: parent.verticalCenter
        width: root.width - x
        spacing: root.compact ? 14 : 18

        // 1) CUSTOM ALARM CLOCK (rings at the exact time you choose!)
        ManiaSlideItem {
            width: parent.width
            height: root.compact ? 236 : 268
            token: root.token; dir: root.dir; active: root.active
            delay: 45; duration: 270; distance: 104

            Card {
                id: alarmCard
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: parent.height - 14
                slant: 18
                padding: root.compact ? 14 : 16
                shadowVisible: true
                shadowColor: Theme.gold
                shadowX: 5
                shadowY: 5

                Column {
                    anchors.fill: parent
                    spacing: root.compact ? 8 : 10

                    // Hour / Minute picker row
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8

                        // HOUR picker
                        Row {
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter
                            ManiaButton {
                                text: "-"
                                quiet: true
                                fontSize: 14
                                barHeight: 24
                                popRoom: 8
                                minWidth: 28
                                hPadding: 4
                                slant: 6
                                shadowSize: 2
                                onClicked: root.pickHour = (root.pickHour + 23) % 24
                            }
                            Slant {
                                width: 52
                                height: 34
                                slant: 8
                                fill: Theme.blue
                                borderColor: Theme.gold
                                borderWidth: 2
                                shadowVisible: false
                                anchors.verticalCenter: parent.verticalCenter

                                CutoutText {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -1
                                    text: Time.use24h ? root.pad2(root.pickHour) : root.pad2(root.pickHour % 12 || 12)
                                    color: Theme.gold
                                    outlineColor: Theme.ink
                                    shadowColor: Theme.ink
                                    outlineWidth: 2
                                    shadowX: 1
                                    shadowY: 1.5
                                    shadowSteps: 1
                                    font.family: Theme.titleFamily
                                    font.pixelSize: 22
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    onWheel: (w) => {
                                        root.pickHour = (root.pickHour + (w.angleDelta.y > 0 ? 1 : 23)) % 24
                                    }
                                }
                            }
                            ManiaButton {
                                text: "+"
                                quiet: true
                                fontSize: 14
                                barHeight: 24
                                popRoom: 8
                                minWidth: 28
                                hPadding: 4
                                slant: 6
                                shadowSize: 2
                                onClicked: root.pickHour = (root.pickHour + 1) % 24
                            }
                        }

                        CutoutText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: ":"
                            color: Theme.gold
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2
                            shadowX: 1
                            shadowY: 1.5
                            shadowSteps: 1
                            font.family: Theme.titleFamily
                            font.pixelSize: 24
                        }

                        // MINUTE picker
                        Row {
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter
                            ManiaButton {
                                text: "-"
                                quiet: true
                                fontSize: 14
                                barHeight: 24
                                popRoom: 8
                                minWidth: 28
                                hPadding: 4
                                slant: 6
                                shadowSize: 2
                                onClicked: root.pickMin = (root.pickMin + 59) % 60
                            }
                            Slant {
                                width: 52
                                height: 34
                                slant: 8
                                fill: Theme.blue
                                borderColor: Theme.gold
                                borderWidth: 2
                                shadowVisible: false
                                anchors.verticalCenter: parent.verticalCenter

                                CutoutText {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -1
                                    text: root.pad2(root.pickMin)
                                    color: Theme.gold
                                    outlineColor: Theme.ink
                                    shadowColor: Theme.ink
                                    outlineWidth: 2
                                    shadowX: 1
                                    shadowY: 1.5
                                    shadowSteps: 1
                                    font.family: Theme.titleFamily
                                    font.pixelSize: 22
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    onWheel: (w) => {
                                        root.pickMin = (root.pickMin + (w.angleDelta.y > 0 ? 1 : 59)) % 60
                                    }
                                }
                            }
                            ManiaButton {
                                text: "+"
                                quiet: true
                                fontSize: 14
                                barHeight: 24
                                popRoom: 8
                                minWidth: 28
                                hPadding: 4
                                slant: 6
                                shadowSize: 2
                                onClicked: root.pickMin = (root.pickMin + 1) % 60
                            }
                        }

                        Slant {
                            visible: !Time.use24h
                            width: 44
                            height: 28
                            slant: 6
                            fill: Theme.ink
                            borderColor: Theme.gold
                            borderWidth: 1.5
                            shadowVisible: false
                            anchors.verticalCenter: parent.verticalCenter
                            Text {
                                anchors.centerIn: parent
                                text: root.pickHour >= 12 ? "PM" : "AM"
                                color: Theme.gold
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 11
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pickHour = (root.pickHour + 12) % 24
                            }
                        }
                    }

                    // Label input + SET ALARM + TEST row
                    Row {
                        width: parent.width
                        spacing: 8

                        Rectangle {
                            width: Math.max(80, parent.width - 170)
                            height: 28
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.tagFill
                            border.color: alarmLabelInput.activeFocus ? Theme.gold : Theme.blue
                            border.width: 2

                            TextInput {
                                id: alarmLabelInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: Text.AlignVCenter
                                color: Theme.white
                                font.family: Theme.monoFamily
                                font.pixelSize: 12
                                maximumLength: 24
                                clip: true
                                onAccepted: {
                                    Alarms.addAlarm(root.pickHour, root.pickMin, alarmLabelInput.text)
                                    alarmLabelInput.text = ""
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                visible: alarmLabelInput.text.length === 0 && !alarmLabelInput.activeFocus
                                text: "ALARM LABEL..."
                                color: Theme.textSub
                                font.family: Theme.monoFamily
                                font.pixelSize: 11
                            }
                        }

                        ManiaButton {
                            text: "+ SET"
                            accent: true
                            fontSize: 12
                            barHeight: 24
                            popRoom: 8
                            minWidth: 74
                            slant: 7
                            shadowSize: 3
                            onClicked: {
                                Alarms.addAlarm(root.pickHour, root.pickMin, alarmLabelInput.text)
                                alarmLabelInput.text = ""
                                alarmList.positionViewAtBeginning()
                            }
                        }

                        ManiaButton {
                            text: "TEST"
                            quiet: true
                            fontSize: 12
                            barHeight: 24
                            popRoom: 8
                            minWidth: 64
                            slant: 7
                            shadowSize: 3
                            onClicked: Alarms.testRing()
                        }
                    }

                    // Saved alarms animated list
                    Item {
                        width: parent.width
                        height: Math.max(58, parent.height - (root.compact ? 86 : 94))

                        Text {
                            anchors.centerIn: parent
                            visible: Alarms.model.count === 0
                            text: "NO ALARMS SET — PICK A TIME & HIT + SET"
                            color: Theme.textSub
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                        }

                        ManiaScrollBar { flick: alarmList }

                        ListView {
                            id: alarmList
                            anchors.fill: parent
                            clip: true
                            spacing: 7
                            model: Alarms.model
                            boundsBehavior: Flickable.StopAtBounds

                            add: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "x"; from: -56; to: 0; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
                                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                                }
                            }
                            displaced: Transition {
                                NumberAnimation { property: "y"; duration: 220; easing.type: Easing.OutCubic }
                            }
                            remove: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "x"; to: 72; duration: 170; easing.type: Easing.InCubic }
                                    NumberAnimation { property: "opacity"; to: 0; duration: 150; easing.type: Easing.InQuad }
                                }
                            }

                            delegate: Slant {
                                id: aRow
                                required property int id
                                required property int hour
                                required property int minute
                                required property string label
                                required property bool enabled
                                width: alarmList.width - 4
                                height: 34
                                slant: 8
                                fill: aRow.enabled ? Theme.tagFill : Theme.surfaceDisabled
                                borderColor: aRow.enabled ? Theme.gold : Theme.track
                                borderWidth: 1.5
                                shadowVisible: false
                                padLeft: 10
                                padRight: 8

                                Item {
                                    anchors.fill: parent

                                    CutoutText {
                                        id: aTime
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.pad2(aRow.hour) + ":" + root.pad2(aRow.minute)
                                        color: aRow.enabled ? Theme.gold : Theme.textDisabled
                                        outlineColor: Theme.ink
                                        shadowColor: Theme.ink
                                        outlineWidth: 1.6
                                        shadowX: 1
                                        shadowY: 1
                                        shadowSteps: 1
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 15
                                    }

                                    Text {
                                        anchors.left: aTime.right
                                        anchors.leftMargin: 10
                                        anchors.right: aToggle.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: aRow.label
                                        elide: Text.ElideRight
                                        color: aRow.enabled ? Theme.white : Theme.textDisabled
                                        font.family: Theme.displayFamily
                                        font.pixelSize: 12
                                    }

                                    Rectangle {
                                        id: aToggle
                                        anchors.right: aDel.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 44
                                        height: 20
                                        color: aRow.enabled ? Theme.green : Theme.track
                                        border.color: Theme.ink
                                        border.width: 1.5

                                        Text {
                                            anchors.centerIn: parent
                                            text: aRow.enabled ? "ON" : "OFF"
                                            color: Theme.white
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 10
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Alarms.toggleAlarm(aRow.id)
                                        }
                                    }

                                    Rectangle {
                                        id: aDel
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 20
                                        height: 20
                                        radius: 10
                                        color: aDelMouse.containsMouse ? Theme.gold : Theme.red
                                        border.color: Theme.ink
                                        border.width: 1.5

                                        Text {
                                            anchors.centerIn: parent
                                            text: "X"
                                            color: Theme.ink
                                            font.family: Theme.displayFamily
                                            font.pixelSize: 10
                                        }
                                        MouseArea {
                                            id: aDelMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Alarms.removeAlarm(aRow.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            CutoutText {
                x: 22
                y: -2
                text: "ALARM CLOCK"
                color: Theme.white
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.4
                shadowX: 1.5
                shadowY: 2
                shadowSteps: 1
                font.family: Theme.logoFamily
                font.pixelSize: 18
            }
        }

        // 2) Precision Stopwatch card
        ManiaSlideItem {
            width: parent.width
            height: root.compact ? 156 : 178
            token: root.token; dir: root.dir; active: root.active
            delay: 100; duration: 320; distance: 128

            Card {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: parent.height - 14
                slant: 18
                padding: root.compact ? 12 : 14
                shadowVisible: true
                shadowColor: Theme.crimson
                shadowX: 5
                shadowY: 5

                Column {
                    anchors.centerIn: parent
                    spacing: root.compact ? 8 : 10

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.fmtSw(root.swElapsedMs)
                        color: root.swRunning ? Theme.gold : Theme.white
                        style: Text.Outline
                        styleColor: Theme.ink
                        font.family: Theme.monoFamily
                        font.pixelSize: root.compact ? 28 : 32
                        font.bold: true
                        textFormat: Text.PlainText
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10

                        ManiaButton {
                            text: root.swRunning ? "STOP" : "START"
                            accent: true
                            fontSize: 13
                            barHeight: 24
                            popRoom: 10
                            minWidth: 84
                            slant: 8
                            shadowSize: 3
                            onClicked: {
                                Pomodoro.swToggle()
                                root.swNowMs = Date.now()
                            }
                        }
                        ManiaButton {
                            text: "LAP"
                            quiet: true
                            fontSize: 13
                            barHeight: 24
                            popRoom: 10
                            minWidth: 70
                            slant: 8
                            shadowSize: 3
                            enabled: root.swElapsedMs > 0
                            onClicked: Pomodoro.swLap()
                        }
                        ManiaButton {
                            text: "RESET"
                            danger: true
                            fontSize: 13
                            barHeight: 24
                            popRoom: 10
                            minWidth: 78
                            slant: 8
                            shadowSize: 3
                            onClicked: {
                                Pomodoro.swReset()
                                root.swNowMs = Date.now()
                            }
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 12
                        visible: root.laps.length > 0
                        Repeater {
                            model: root.laps.slice(0, 3)
                            Text {
                                required property var modelData
                                required property int index
                                text: "L" + (root.laps.length - index) + " " + root.fmtSw(modelData)
                                color: index === 0 ? Theme.cyan : Theme.muted
                                font.family: Theme.monoFamily
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }

            CutoutText {
                x: 22
                y: -2
                text: "TIME ATTACK"
                color: Theme.white
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.4
                shadowX: 1.5
                shadowY: 2
                shadowSteps: 1
                font.family: Theme.logoFamily
                font.pixelSize: 18
            }
        }
    }
}
