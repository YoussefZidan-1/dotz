import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Inline Sonic Mania Hub content rendered INSIDE Bar.qml itself so the
// yellow Bar physically expands downward into MAIN MENU / CALENDAR / NOTES /
// POMODORO / CLOCKS / SOUND TEST as ONE seamless continuous object!
Item {
    id: win

    property bool active: false
    property real menuWidth: 1140
    property real menuHeight: 680

    readonly property bool shown: active
    readonly property string tab: ShellState.dashboardTab
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isPresent && battery.percentage >= 0
    readonly property bool charging: hasBattery && (battery.state === 1 || battery.state === 5)

    readonly property var modeItems: [
        { id: "home",     label: "MAIN MENU" },
        { id: "calendar", label: "CALENDAR" },
        { id: "notes",    label: "NOTES" },
        { id: "pomodoro", label: "POMODORO" },
        { id: "clock",    label: "CLOCKS" },
        { id: "media",    label: "SOUND TEST" }
    ]

    property bool entered: false
    property int viewDir: 1
    property int tabToken: 0
    property real shadowKickX: 0

    // Cava.active is owned solely by shell.qml::syncCava() (avoid duplicate ownership).
    Component.onCompleted: {
        if (active) {
            win.entered = true
            win.tabToken++
            forceActiveFocus()
        }
    }

    onActiveChanged: {
        if (active) {
            win.entered = true
            win.tabToken++
            forceActiveFocus()
        } else {
            carousel.dropdownOpen = false
            win.entered = false
        }
    }

    function switchMode(id, dir) {
        if (id === win.tab) return
        win.viewDir = dir
        ShellState.dashboardTab = id
        win.tabToken++
        shadowKickAnim.restart()
    }

    function backAction() {
        if (carousel.dropdownOpen) {
            carousel.dropdownOpen = false
        } else if (win.tab !== "home") {
            win.switchMode("home", -1)
        } else {
            ShellState.closePanel()
        }
    }

    Connections {
        target: ShellState
        function onDashboardTabChanged() {
            if (win.active) {
                win.tabToken++
                shadowKickAnim.restart()
            }
        }
    }

    NumberAnimation {
        id: shadowKickAnim
        target: win
        property: "shadowKickX"
        from: win.viewDir * 24
        to: 0
        duration: 380
        easing.type: Easing.OutCubic
    }

    width: menuWidth
    height: menuHeight
    focus: active

    function _textInputFocused() {
        const fi = win.Window.activeFocusItem
        if (!fi) return false
        const cn = String(fi.toString())
        return cn.indexOf("TextInput") >= 0 || cn.indexOf("TextEdit") >= 0 || fi.hasOwnProperty("cursorPosition")
    }

    Keys.onEscapePressed: win.backAction()
    Keys.onLeftPressed: (e) => {
        if (win.tab !== "notes" && !win._textInputFocused()) {
            carousel.prev()
            e.accepted = true
        }
    }
    Keys.onRightPressed: (e) => {
        if (win.tab !== "notes" && !win._textInputFocused()) {
            carousel.next()
            e.accepted = true
        }
    }
    Keys.onSpacePressed: (e) => {
        if (win.tab === "media") {
            Media.toggle()
            e.accepted = true
        }
    }

    PanelFrame {
        id: frame
        anchors.fill: parent
        padding: win.menuHeight < 640 ? 18 : 22
        borderWidth: 0
        showShadow: false
        showTopBorder: false
        animActive: win.active

        readonly property bool compact: body.height < 525

                // ---------------- TOP HEADER ROW (FIXED ARROWS!) ----------------
                Item {
                    id: header
                    z: 50
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: frame.compact ? 72 : 80

                    BackBadge {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        keyText: "B"
                        label: win.tab === "home" ? "BACK" : "MENU"
                        onClicked: win.backAction()
                    }

                    ModeCarousel {
                        id: carousel
                        anchors.centerIn: parent
                        readonly property real availW: Math.max(260, header.width - 280)
                        width: Math.min(590, availW)
                        scale: Math.min(1.0, availW / 590)
                        items: win.modeItems
                        currentId: win.tab
                        fontSize: 42
                        ribbonHeight: 44
                        pointSize: 32
                        toothCount: 6
                        onPicked: (id, dir) => win.switchMode(id, dir)
                    }

                    // Right badge: live Pomodoro countdown when running, else Theme name (opens Themes gallery!)
                    Slant {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: rightBadgeTxt.implicitWidth + 36
                        height: 30
                        slant: 10
                        fill: Pomodoro.running ? Theme.blue : (rightBadgeMouse.containsMouse ? Theme.blue : Theme.ink)
                        shadowVisible: true
                        shadowColor: Pomodoro.running ? Theme.gold : (rightBadgeMouse.containsMouse ? Theme.gold : Theme.crimson)
                        shadowX: 4
                        shadowY: 4
                        lift: rightBadgeMouse.containsMouse ? 2 : 0

                        CutoutText {
                            id: rightBadgeTxt
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: rightBadgeMouse.containsMouse ? -12 : -10
                            Behavior on y { SpringAnimation { spring: 6.2; damping: 0.34; mass: 0.6 } }
                            text: Pomodoro.running ? Pomodoro.timeText : Theme.name.toUpperCase()
                            color: Theme.gold
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2.2
                            shadowX: 1.5
                            shadowY: 2
                            shadowSteps: 2
                            font.family: Pomodoro.running ? Theme.monoFamily : Theme.logoFamily
                            font.pixelSize: Pomodoro.running ? 16 : 19
                            font.letterSpacing: 1.2
                        }

                        MouseArea {
                            id: rightBadgeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (Pomodoro.running) win.switchMode("pomodoro", 1)
                                else ShellState.openSettings("themes")
                            }
                        }
                    }
                }

                // ---------------- BODY (PURE GPU PER-ELEMENT SLIDES!) ----------------
                Item {
                    id: body
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: header.bottom
                    anchors.bottom: parent.bottom
                    anchors.topMargin: frame.compact ? 12 : 18

                    // ============ 1) HOME: MAIN MENU ============
                    Item {
                        anchors.fill: parent
                        visible: win.tab === "home"

                        readonly property real leftW: Math.round(width * 0.46)
                        readonly property real gap: 26

                        // Left SpaceViewport slides in independently (fastest!)
                        ManiaSlideItem {
                            x: -frame.padding + 3
                            y: 0
                            width: parent.leftW + frame.padding
                            height: body.height
                            token: win.tabToken
                            dir: win.viewDir
                            active: win.entered && win.tab === "home"
                            delay: 0
                            duration: 240
                            distance: 84

                            SpaceViewport {
                                anchors.fill: parent
                                cut: 102
                                padding: 24

                                Column {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    spacing: frame.compact ? 11 : 16

                                    Column {
                                        width: parent.width
                                        spacing: frame.compact ? 4 : 6

                                        CutoutText {
                                            text: "TIME ATTACK"
                                            uppercase: true
                                            color: Theme.cyan
                                            outlineColor: Theme.ink
                                            shadowColor: Theme.ink
                                            outlineWidth: 2.2
                                            shadowX: 1.5
                                            shadowY: 2
                                            shadowSteps: 1
                                            font.family: Theme.logoFamily
                                            font.pixelSize: frame.compact ? 15 : 18
                                            font.letterSpacing: 1.6
                                        }

                                        Row {
                                            spacing: 12
                                            CutoutText {
                                                text: Time.time
                                                color: Theme.gold
                                                bottomColor: Theme.goldDeep
                                                outlineColor: Theme.ink
                                                shadowColor: Theme.goldDeep
                                                outlineWidth: 3.2
                                                shadowX: 3
                                                shadowY: 4
                                                shadowSteps: 2
                                                font.family: Theme.displayFamily
                                                font.pixelSize: frame.compact ? 46 : 54
                                                font.letterSpacing: 1.8
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            Slant {
                                                width: 48
                                                height: 26
                                                slant: 8
                                                fill: Theme.blue
                                                borderColor: Theme.ink
                                                borderWidth: 2
                                                shadowVisible: true
                                                shadowColor: Theme.crimson
                                                shadowX: 3
                                                shadowY: 3
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.verticalCenterOffset: -4

                                                CutoutText {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: -7
                                                    text: Time.seconds
                                                    color: Theme.white
                                                    outlineColor: Theme.ink
                                                    shadowColor: Theme.ink
                                                    outlineWidth: 2
                                                    shadowX: 1
                                                    shadowY: 1.5
                                                    shadowSteps: 1
                                                    font.family: Theme.monoFamily
                                                    font.pixelSize: 15
                                                }
                                            }
                                        }

                                        CutoutText {
                                            text: Time.dateLong
                                            uppercase: true
                                            color: Theme.white
                                            outlineColor: Theme.ink
                                            shadowColor: Theme.ink
                                            outlineWidth: 2.2
                                            shadowX: 1.5
                                            shadowY: 2
                                            shadowSteps: 1
                                            font.family: Theme.displayFamily
                                            font.pixelSize: 16
                                        }

                                        Slant {
                                            width: uptimeTxt.implicitWidth + 32
                                            height: 24
                                            slant: 8
                                            fill: Theme.ink
                                            borderColor: Theme.blue
                                            borderWidth: 2
                                            shadowVisible: false

                                            CutoutText {
                                                id: uptimeTxt
                                                anchors.centerIn: parent
                                                anchors.verticalCenterOffset: -2
                                                text: "UPTIME  " + SysStats.uptimeText
                                                color: Theme.green
                                                outlineColor: Theme.ink
                                                shadowColor: Theme.ink
                                                outlineWidth: 1.5
                                                shadowX: 1
                                                shadowY: 1
                                                shadowSteps: 1
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 11
                                            }
                                        }
                                    }

                                    Row {
                                        width: Math.max(100, parent.width - 28)
                                        height: 5
                                        Rectangle { width: parent.width * 0.50; height: 5; color: Theme.blue }
                                        Rectangle { width: parent.width * 0.25; height: 5; color: Theme.red }
                                        Rectangle { width: parent.width * 0.25; height: 5; color: Theme.green }
                                    }

                                    Column {
                                        visible: Media.hasPlayer
                                        width: Math.max(140, parent.width - 24)
                                        spacing: 10

                                        Row {
                                            spacing: 10
                                            CutoutText {
                                                text: "NOW PLAYING"
                                                color: Theme.gold
                                                outlineColor: Theme.ink
                                                shadowColor: Theme.ink
                                                outlineWidth: 2.2
                                                shadowX: 1.5
                                                shadowY: 2
                                                shadowSteps: 1
                                                font.family: Theme.logoFamily
                                                font.pixelSize: 17
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            EqBars { playing: Media.playing; color: Theme.cyan; height: 14; anchors.verticalCenter: parent.verticalCenter }
                                        }

                                        CutoutText {
                                            width: parent.width
                                            text: Media.title.length > 0 ? Media.title : "NO TITLE"
                                            uppercase: true
                                            elide: Text.ElideRight
                                            color: Theme.white
                                            outlineColor: Theme.ink
                                            shadowColor: Theme.ink
                                            outlineWidth: 2.4
                                            shadowX: 2
                                            shadowY: 2.5
                                            shadowSteps: 1
                                            font.family: Theme.displayFamily
                                            font.pixelSize: 21
                                        }

                                        Text {
                                            width: parent.width
                                            text: Media.artist.length > 0 ? Media.artist : "UNKNOWN ARTIST"
                                            elide: Text.ElideRight
                                            color: Theme.muted
                                            font.family: Theme.displayFamily
                                            font.pixelSize: 14
                                            textFormat: Text.PlainText
                                        }

                                        Row {
                                            spacing: 12
                                            topPadding: 4
                                            PlayPauseMorph {
                                                playing: Media.playing
                                                enabled: Media.hasPlayer
                                                barWidth: 68
                                                barHeight: 30
                                                slant: 9
                                                iconSize: 22
                                                shadowSize: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                onClicked: Media.toggle()
                                            }
                                            ManiaButton { text: "SOUND TEST"; quiet: true; fontSize: 14; barHeight: 30; popRoom: 14; minWidth: 128; slant: 9; shadowSize: 4; anchors.verticalCenter: parent.verticalCenter; onClicked: win.switchMode("media", 1) }
                                        }
                                    }

                                    Column {
                                        visible: !Media.hasPlayer
                                        width: Math.max(140, parent.width - 24)
                                        spacing: 10
                                        topPadding: 8

                                        PixelIcon { kind: "note"; size: 48; color: Theme.gold; accentColor: Theme.goldDeep }
                                        CutoutText {
                                            text: "SOUND TEST"
                                            color: Theme.gold
                                            bottomColor: Theme.goldDeep
                                            outlineColor: Theme.ink
                                            shadowColor: Theme.ink
                                            outlineWidth: 2.6
                                            shadowX: 2
                                            shadowY: 3
                                            shadowSteps: 2
                                            font.family: Theme.logoFamily
                                            font.pixelSize: 26
                                        }
                                        ManiaButton { text: "OPEN PLAYER"; accent: true; fontSize: 14; barHeight: 28; popRoom: 14; minWidth: 138; slant: 9; shadowSize: 4; onClicked: win.switchMode("media", 1) }
                                    }
                                }
                            }
                        }

                        // Right column: responsive spacing so ZERO elements collapse even on 720p!
                        Column {
                            x: parent.leftW + parent.gap
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x
                            spacing: frame.compact ? 14 : 20

                            // 1) OPTIONS sliders card
                            ManiaSlideItem {
                                width: parent.width
                                height: slidersCard.height + 14
                                token: win.tabToken
                                dir: win.viewDir
                                active: win.entered && win.tab === "home"
                                delay: 30
                                duration: 250
                                distance: 96

                                Card {
                                    id: slidersCard
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    height: Brightness.available ? (frame.compact ? 148 : 168) : (frame.compact ? 88 : 100)
                                    slant: 20; padding: frame.compact ? 14 : 18
                                    shadowVisible: true; shadowColor: Theme.crimson; shadowX: 6; shadowY: 6

                                    Column {
                                        anchors.fill: parent
                                        spacing: frame.compact ? 12 : 16

                                        ManiaSlider {
                                            width: parent.width; text: "VOLUME"
                                            implicitHeight: frame.compact ? 52 : 56
                                            iconKind: Audio.muted ? "muted" : "speaker"; iconLevel: Audio.volume
                                            value: Audio.muted ? 0 : Audio.volume
                                            accent: Audio.muted ? Theme.red : Theme.cyan
                                            accentDeep: Audio.muted ? Theme.redDeep : Theme.cyanDeep
                                            valueText: Audio.muted ? "MUTED" : Math.round(Audio.volume * 100) + "%"
                                            active: Audio.available
                                            onMoved: (v) => { if (Audio.muted) Audio.setMuted(false); Audio.setVolume(v) }
                                        }

                                        ManiaSlider {
                                            visible: Brightness.available; width: parent.width; text: "BRIGHTNESS"
                                            implicitHeight: frame.compact ? 52 : 56
                                            iconKind: "sun"; value: Brightness.percent
                                            accent: Theme.gold; accentDeep: Theme.goldDeep
                                            active: Brightness.available
                                            onMoved: (v) => Brightness.setPercent(v)
                                        }
                                    }
                                }

                                CutoutText {
                                    x: 26; y: -5; text: "OPTIONS"; color: Theme.white
                                    outlineColor: Theme.ink; shadowColor: Theme.ink
                                    outlineWidth: 2.6; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                                    font.family: Theme.displayFamily; font.pixelSize: frame.compact ? 23 : 26
                                }
                            }

                            // 2) SYSTEM METERS row (staggered speed!)
                            ManiaSlideItem {
                                width: parent.width
                                height: frame.compact ? 98 : 112
                                token: win.tabToken
                                dir: win.viewDir
                                active: win.entered && win.tab === "home"
                                delay: 80
                                duration: 300
                                distance: 118

                                Row {
                                    anchors.fill: parent
                                    spacing: frame.compact ? 12 : 16
                                    readonly property int count: win.hasBattery ? 3 : 2
                                    readonly property real cardW: Math.floor((width - spacing * (count - 1)) / count)

                                    Item {
                                        width: parent.cardW; height: parent.height
                                        Card {
                                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                            height: frame.compact ? 78 : 88; slant: 14; padding: frame.compact ? 10 : 13
                                            Column {
                                                anchors.centerIn: parent; spacing: 4; width: parent.width
                                                BlockMeter { width: parent.width; height: frame.compact ? 34 : 40; slant: 7; segments: 8; fontSize: 13; value: SysStats.cpu; color: SysStats.cpu > 0.85 ? Theme.red : Theme.cyan }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(SysStats.cpu * 100) + "% LOAD"; color: Theme.muted; font.family: Theme.monoFamily; font.pixelSize: 10 }
                                            }
                                        }
                                        CutoutText { x: 18; y: -2; text: "CPU"; color: Theme.white; outlineColor: Theme.ink; shadowColor: Theme.ink; outlineWidth: 2.2; shadowX: 1.5; shadowY: 2; shadowSteps: 1; font.family: Theme.logoFamily; font.pixelSize: frame.compact ? 20 : 23 }
                                    }

                                    Item {
                                        width: parent.cardW; height: parent.height
                                        Card {
                                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                            height: frame.compact ? 78 : 88; slant: 14; padding: frame.compact ? 10 : 13
                                            Column {
                                                anchors.centerIn: parent; spacing: 4; width: parent.width
                                                BlockMeter { width: parent.width; height: frame.compact ? 34 : 40; slant: 7; segments: 8; fontSize: 13; value: SysStats.mem; color: Theme.green }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: SysStats.memUsed.toFixed(1) + "/" + SysStats.memTotal.toFixed(0) + "GB"; color: Theme.muted; font.family: Theme.monoFamily; font.pixelSize: 10 }
                                            }
                                        }
                                        CutoutText { x: 18; y: -2; text: "RAM"; color: Theme.white; outlineColor: Theme.ink; shadowColor: Theme.ink; outlineWidth: 2.2; shadowX: 1.5; shadowY: 2; shadowSteps: 1; font.family: Theme.logoFamily; font.pixelSize: frame.compact ? 20 : 23 }
                                    }

                                    Item {
                                        visible: win.hasBattery; width: visible ? parent.cardW : 0; height: parent.height
                                        Card {
                                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                            height: frame.compact ? 78 : 88; slant: 14; padding: frame.compact ? 10 : 13
                                            Column {
                                                anchors.centerIn: parent; spacing: 4; width: parent.width
                                                BlockMeter { width: parent.width; height: frame.compact ? 34 : 40; slant: 7; segments: 8; fontSize: 13; value: win.hasBattery ? win.battery.percentage : 0; color: win.charging ? Theme.cyan : (win.battery.percentage > 0.3 ? Theme.gold : Theme.red) }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: win.hasBattery ? (win.charging ? "CHARGING" : "BATTERY") : ""; color: Theme.muted; font.family: Theme.monoFamily; font.pixelSize: 10 }
                                            }
                                        }
                                        CutoutText { x: 18; y: -2; text: "BAT"; color: Theme.white; outlineColor: Theme.ink; shadowColor: Theme.ink; outlineWidth: 2.2; shadowX: 1.5; shadowY: 2; shadowSteps: 1; font.family: Theme.logoFamily; font.pixelSize: frame.compact ? 20 : 23 }
                                    }
                                }
                            }

                            // 3) Crisp SETTINGS & POWER buttons side-by-side!
                            ManiaSlideItem {
                                width: parent.width
                                height: frame.compact ? 50 : 56
                                token: win.tabToken
                                dir: win.viewDir
                                active: win.entered && win.tab === "home"
                                delay: 130
                                duration: 330
                                distance: 136

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 10

                                    ManiaButton {
                                        text: "SETTINGS"
                                        iconKind: "star"
                                        accent: true
                                        fontSize: frame.compact ? 14 : 16
                                        barHeight: frame.compact ? 32 : 36
                                        popRoom: 14
                                        hPadding: 14
                                        minWidth: 122
                                        slant: 10
                                        shadowSize: 4
                                        onClicked: ShellState.openSettings("appearance")
                                    }

                                    ManiaButton {
                                        text: "CONTROLS"
                                        iconKind: "control"
                                        quiet: true
                                        fontSize: frame.compact ? 14 : 16
                                        barHeight: frame.compact ? 32 : 36
                                        popRoom: 14
                                        hPadding: 14
                                        minWidth: 122
                                        slant: 10
                                        shadowSize: 4
                                        onClicked: ShellState.openPanel("controlCenter")
                                    }

                                    ManiaButton {
                                        text: "SHOT"
                                        quiet: true
                                        fontSize: frame.compact ? 14 : 16
                                        barHeight: frame.compact ? 32 : 36
                                        popRoom: 14
                                        hPadding: 14
                                        minWidth: 82
                                        slant: 10
                                        shadowSize: 4
                                        onClicked: { ShellState.closePanel(); Screenshot.captureDelayed("region", 250) }
                                    }

                                    ManiaButton {
                                        text: "POWER"
                                        iconKind: "power"
                                        danger: true
                                        fontSize: frame.compact ? 14 : 16
                                        barHeight: frame.compact ? 32 : 36
                                        popRoom: 14
                                        hPadding: 14
                                        minWidth: 112
                                        slant: 10
                                        shadowSize: 4
                                        onClicked: ShellState.openPanel("power")
                                    }
                                }
                            }

                            CutoutText {
                                anchors.right: parent.right
                                text: "CLICK HEADER OR < > TO SWITCH  /  ESC: CLOSE"
                                color: Theme.white; outlineColor: Theme.ink; shadowColor: Theme.ink
                                outlineWidth: 1.8; shadowX: 1; shadowY: 1.5; shadowSteps: 1
                                font.family: Theme.monoFamily; font.pixelSize: 10
                            }
                        }
                    }

                    // ============ 2) CALENDAR (lazy-loaded: 0 RAM when hidden!) ============
                    Loader {
                        anchors.fill: parent
                        active: win.active && win.tab === "calendar"
                        sourceComponent: CalendarView {
                            framePadding: frame.padding
                            token: win.tabToken
                            dir: win.viewDir
                            active: win.entered && win.tab === "calendar"
                        }
                    }

                    // ============ 3) NOTES ============
                    Loader {
                        anchors.fill: parent
                        active: win.active && win.tab === "notes"
                        sourceComponent: NotesView {
                            framePadding: frame.padding
                            token: win.tabToken
                            dir: win.viewDir
                            active: win.entered && win.tab === "notes"
                        }
                    }

                    // ============ 4) POMODORO ============
                    Loader {
                        anchors.fill: parent
                        active: win.active && win.tab === "pomodoro"
                        sourceComponent: PomodoroView {
                            framePadding: frame.padding
                            token: win.tabToken
                            dir: win.viewDir
                            active: win.entered && win.tab === "pomodoro"
                        }
                    }

                    // ============ 5) CLOCKS ============
                    Loader {
                        anchors.fill: parent
                        active: win.active && win.tab === "clock"
                        sourceComponent: ClockView {
                            framePadding: frame.padding
                            token: win.tabToken
                            dir: win.viewDir
                            active: win.entered && win.tab === "clock"
                        }
                    }

                    // ============ 6) SOUND TEST (MEDIA + REAL CAVA, SAME WINDOW!) ============
                    Loader {
                        anchors.fill: parent
                        active: win.active && win.tab === "media"
                        sourceComponent: MediaView {
                            framePadding: frame.padding
                            token: win.tabToken
                            dir: win.viewDir
                            active: win.entered && win.tab === "media"
                        }
                    }
                }
    }
}
