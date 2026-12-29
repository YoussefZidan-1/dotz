import QtQuick
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Authentic Sonic Mania Calendar view:
// Left starry viewport shows the selected date hero & year stats.
// Right panel renders a crisp interactive month grid with PREV/TODAY/NEXT.
Item {
    id: root

    property real framePadding: 26
    property int token: 0
    property int dir: 1
    property bool active: false
    property int viewYear: (new Date()).getFullYear()
    property int viewMonth: (new Date()).getMonth()
    property int selYear: (new Date()).getFullYear()
    property int selMonth: (new Date()).getMonth()
    property int selDay: (new Date()).getDate()

    readonly property var monthNames: [
        "JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
        "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"
    ]
    readonly property var weekNames: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    readonly property var fullWeekNames: ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]

    property date today: new Date()
    readonly property int todayY: today.getFullYear()
    readonly property int todayM: today.getMonth()
    readonly property int todayD: today.getDate()

    Timer {
        interval: 30000
        repeat: true
        running: root.visible
        onTriggered: {
            const n = new Date()
            if (n.getDate() !== root.todayD || n.getMonth() !== root.todayM || n.getFullYear() !== root.todayY) {
                root.today = n
            }
        }
    }
    onVisibleChanged: {
        if (visible) root.today = new Date()
    }

    readonly property var selDateObj: new Date(selYear, selMonth, selDay)
    readonly property int dayOfYear: {
        return Math.floor((Date.UTC(selYear, selMonth, selDay) - Date.UTC(selYear, 0, 0)) / 86400000)
    }
    readonly property int daysInYear: ((selYear % 4 === 0 && selYear % 100 !== 0) || selYear % 400 === 0) ? 366 : 365
    readonly property int daysLeft: Math.max(0, daysInYear - dayOfYear)

    readonly property var cells: {
        const firstDow = new Date(viewYear, viewMonth, 1).getDay()
        const daysCur = new Date(viewYear, viewMonth + 1, 0).getDate()
        const daysPrev = new Date(viewYear, viewMonth, 0).getDate()
        const out = []
        for (let i = 0; i < 42; i++) {
            const offset = i - firstDow + 1
            if (offset <= 0) {
                const pm = viewMonth === 0 ? 11 : viewMonth - 1
                const py = viewMonth === 0 ? viewYear - 1 : viewYear
                out.push({ d: daysPrev + offset, m: pm, y: py, cur: false })
            } else if (offset > daysCur) {
                const nm = viewMonth === 11 ? 0 : viewMonth + 1
                const ny = viewMonth === 11 ? viewYear + 1 : viewYear
                out.push({ d: offset - daysCur, m: nm, y: ny, cur: false })
            } else {
                out.push({ d: offset, m: viewMonth, y: viewYear, cur: true })
            }
        }
        return out
    }

    function prevMonth() {
        if (viewMonth === 0) { viewMonth = 11; viewYear-- }
        else viewMonth--
    }
    function nextMonth() {
        if (viewMonth === 11) { viewMonth = 0; viewYear++ }
        else viewMonth++
    }
    function goToday() {
        const t = new Date()
        viewYear = t.getFullYear(); viewMonth = t.getMonth()
        selYear = viewYear; selMonth = viewMonth; selDay = t.getDate()
    }

    readonly property real leftW: Math.round(width * 0.40)

    // Left: Selected day hero in starry SpaceViewport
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
            padding: 24

        Column {
            width: parent.width - 14
            spacing: 16

            CutoutText {
                text: root.fullWeekNames[root.selDateObj.getDay()]
                color: Theme.cyan
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.2
                shadowX: 1.5
                shadowY: 2
                shadowSteps: 1
                font.family: Theme.logoFamily
                font.pixelSize: 20
                font.letterSpacing: 1.6
            }

            CutoutText {
                text: (root.selDay < 10 ? "0" : "") + root.selDay
                color: Theme.gold
                bottomColor: Theme.goldDeep
                outlineColor: Theme.ink
                shadowColor: Theme.goldDeep
                outlineWidth: 4
                shadowX: 4
                shadowY: 5
                shadowSteps: 3
                font.family: Theme.displayFamily
                font.pixelSize: 88
                font.letterSpacing: 2
            }

            CutoutText {
                text: root.monthNames[root.selMonth] + " " + root.selYear
                color: Theme.white
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.4
                shadowX: 2
                shadowY: 2.5
                shadowSteps: 1
                font.family: Theme.displayFamily
                font.pixelSize: 22
            }

            Row {
                width: Math.max(80, parent.width - 20)
                height: 5
                Rectangle { width: parent.width * 0.50; height: 5; color: Theme.blue }
                Rectangle { width: parent.width * 0.25; height: 5; color: Theme.red }
                Rectangle { width: parent.width * 0.25; height: 5; color: Theme.green }
            }

            Column {
                width: parent.width
                spacing: 8

                Text {
                    text: "DAY " + root.dayOfYear + " OF " + root.daysInYear
                    color: Theme.gold
                    font.family: Theme.monoFamily
                    font.pixelSize: 13
                }
                Text {
                    text: root.daysLeft + " DAYS LEFT IN " + root.selYear
                    color: Theme.muted
                    font.family: Theme.monoFamily
                    font.pixelSize: 12
                }
                BlockMeter {
                    width: Math.max(100, parent.width - 24)
                    height: 24
                    slant: 7
                    segments: 12
                    fontSize: 10
                    value: root.dayOfYear / Math.max(1, root.daysInYear)
                    color: Theme.cyan
                }
            }
        }
        }
    }

    // Right: Interactive month grid (each section slides in independently!)
    Column {
        x: root.leftW + 24
        y: 0
        width: root.width - x
        height: root.height
        spacing: 14

        // Month navigation header
        ManiaSlideItem {
            width: parent.width
            height: 46
            token: root.token; dir: root.dir; active: root.active
            delay: 30; duration: 250; distance: 96

            Item {
                anchors.fill: parent

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                ManiaButton {
                    text: "<"
                    quiet: true
                    fontSize: 18
                    barHeight: 28
                    popRoom: 12
                    minWidth: 48
                    slant: 8
                    shadowSize: 4
                    onClicked: root.prevMonth()
                }
                ManiaButton {
                    text: "TODAY"
                    accent: true
                    fontSize: 14
                    barHeight: 28
                    popRoom: 12
                    minWidth: 82
                    slant: 9
                    shadowSize: 4
                    onClicked: root.goToday()
                }
                ManiaButton {
                    text: ">"
                    quiet: true
                    fontSize: 18
                    barHeight: 28
                    popRoom: 12
                    minWidth: 48
                    slant: 8
                    shadowSize: 4
                    onClicked: root.nextMonth()
                }
            }

            CutoutText {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.monthNames[root.viewMonth] + " " + root.viewYear
                color: Theme.gold
                bottomColor: Theme.goldDeep
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.8
                shadowX: 2
                shadowY: 3
                shadowSteps: 2
                font.family: Theme.displayFamily
                font.pixelSize: 22
            }
            }
        }

        // Weekday headers
        ManiaSlideItem {
            width: parent.width
            height: 26
            token: root.token; dir: root.dir; active: root.active
            delay: 75; duration: 280; distance: 112

            Grid {
                anchors.fill: parent
                columns: 7
                rowSpacing: 8
                columnSpacing: 8
                readonly property real cellW: Math.floor((width - columnSpacing * 6) / 7)

            Repeater {
                model: root.weekNames
                Slant {
                    required property string modelData
                    width: parent.cellW
                    height: 26
                    slant: 7
                    fill: Theme.blue
                    borderColor: Theme.ink
                    borderWidth: 2
                    shadowVisible: false

                    CutoutText {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -2
                        text: modelData
                        color: Theme.white
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 1.6
                        shadowX: 1
                        shadowY: 1.5
                        shadowSteps: 1
                        font.family: Theme.logoFamily
                        font.pixelSize: 12
                    }
                }
            }
            }
        }

        // 6x7 day grid
        ManiaSlideItem {
            width: parent.width
            height: Math.max(240, root.height - 102)
            token: root.token; dir: root.dir; active: root.active
            delay: 120; duration: 330; distance: 132

            Grid {
                id: dayGrid
                anchors.fill: parent
                columns: 7
                rowSpacing: 9
                columnSpacing: 8
                readonly property real cellW: Math.floor((width - columnSpacing * 6) / 7)
                readonly property real cellH: Math.max(38, Math.floor((height - rowSpacing * 5) / 6))

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: (event) => {
                    if (event.angleDelta.y > 0) root.prevMonth()
                    else if (event.angleDelta.y < 0) root.nextMonth()
                    event.accepted = true
                }
            }

            Repeater {
                model: root.cells
                Item {
                    id: dayTile
                    required property var modelData
                    readonly property bool isToday: modelData.y === root.todayY && modelData.m === root.todayM && modelData.d === root.todayD
                    readonly property bool isSel: modelData.y === root.selYear && modelData.m === root.selMonth && modelData.d === root.selDay
                    readonly property bool hovered: dm.containsMouse
                    width: dayGrid.cellW
                    height: dayGrid.cellH
                    opacity: modelData.cur ? 1.0 : 0.42

                    Slant {
                        anchors.fill: parent
                        slant: 9
                        fill: dayTile.isToday ? Theme.blue : (dayTile.isSel ? Theme.gold : Theme.ink)
                        borderColor: Theme.ink
                        borderWidth: dayTile.isSel || dayTile.isToday ? 2.5 : 0
                        shadowVisible: dayTile.isToday || dayTile.isSel || dayTile.hovered
                        shadowColor: dayTile.isToday ? Theme.crimson : (dayTile.isSel ? Theme.ink : Theme.crimson)
                        shadowX: 4
                        shadowY: 4
                        lift: dayTile.hovered ? 2 : 0

                        Text {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: dayTile.hovered || dayTile.isSel ? -3 : -1
                            text: String(dayTile.modelData.d)
                            color: dayTile.isToday ? Theme.gold : (dayTile.isSel ? Theme.ink : Theme.white)
                            style: Text.Outline
                            styleColor: dayTile.isSel ? Theme.white : Theme.ink
                            font.family: Theme.logoFamily
                            font.pixelSize: 18
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            visible: dayTile.isToday && Alarms.hasEnabledAlarm
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            width: 6; height: 6; radius: 3
                            color: Theme.gold
                            border.color: Theme.ink; border.width: 1
                        }
                    }

                    MouseArea {
                        id: dm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.selYear = dayTile.modelData.y
                            root.selMonth = dayTile.modelData.m
                            root.selDay = dayTile.modelData.d
                            if (!dayTile.modelData.cur) {
                                root.viewYear = dayTile.modelData.y
                                root.viewMonth = dayTile.modelData.m
                            }
                        }
                    }
                }
            }
            }
        }
    }
}
