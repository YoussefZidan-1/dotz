pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Shared clock, date, and persistent custom clock preferences (~/.local/share/dotz/clock.json).
// Changing 24H/12H, seconds visibility, or color style updates BOTH the Bar clock
// and the ClockView hero clock immediately and survives reboots.
Singleton {
    id: root

    property date now: new Date()
    property int tick: 0

    // Persisted preferences
    property bool use24h: true
    property bool showSec: true
    property int styleIdx: 0   // 0 = gold, 1 = cyan, 2 = red
    property bool prefsLoaded: false

    readonly property string prefsDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string prefsPath: prefsDir + "/clock.json"

    readonly property color heroTop: styleIdx === 0 ? Theme.gold : (styleIdx === 1 ? Theme.cyan : Theme.red)
    readonly property color heroBot: styleIdx === 0 ? Theme.goldDeep : (styleIdx === 1 ? Theme.cyanDeep : Theme.crimson)

    readonly property string hh: pad(now.getHours())
    readonly property string hh12: pad(now.getHours() % 12 || 12)
    readonly property string mm: pad(now.getMinutes())
    readonly property string ss: pad(now.getSeconds())
    readonly property string ampm: use24h ? "" : (now.getHours() >= 12 ? "PM" : "AM")
    readonly property string time: (use24h ? hh : hh12) + ":" + mm
    readonly property string timeDisplay: time + (showSec ? (":" + ss) : "") + (ampm.length > 0 ? " " + ampm : "")
    readonly property string timeFull: hh + ":" + mm + ":" + ss
    readonly property string seconds: ss
    readonly property string weekday: ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"][now.getDay()]
    readonly property string weekdayShort: weekday.slice(0, 3)
    readonly property string day: pad(now.getDate())
    readonly property string month: ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"][now.getMonth()]
    readonly property string year: String(now.getFullYear())
    readonly property string date: weekdayShort + " " + day + " " + month + " " + year
    readonly property string dateLong: weekday + ", " + day + " " + month + " " + year
    readonly property string minuteKey: hh + ":" + mm
    readonly property string dayKey: year + "-" + pad(now.getMonth() + 1) + "-" + day
    property int secondConsumers: 0
    readonly property bool needSeconds: root.showSec || root.secondConsumers > 0

    onNeedSecondsChanged: {
        const d = new Date()
        root.now = d
        clockTick.interval = root.needSeconds
            ? Math.max(50, 1015 - (d.getTime() % 1000))
            : Math.max(50, 60015 - (d.getTime() % 60000))
        clockTick.restart()
    }

    function pad(n) {
        return n < 10 ? "0" + n : String(n)
    }

    FileView {
        id: prefsFile
        path: root.prefsPath
        blockLoading: true
        printErrors: false
        onLoaded: root.loadPrefs()
        onLoadFailed: {
            root.prefsLoaded = true
            Quickshell.execDetached(["mkdir", "-p", root.prefsDir])
        }
    }

    function loadPrefs() {
        if (root.prefsLoaded) return
        root.prefsLoaded = true
        const raw = prefsFile.text()
        if (!raw || raw.trim().length === 0) return
        try {
            const d = JSON.parse(raw)
            if (typeof d.use24h === "boolean") root.use24h = d.use24h
            if (typeof d.showSec === "boolean") root.showSec = d.showSec
            if (typeof d.styleIdx === "number") root.styleIdx = Math.max(0, Math.min(2, Math.floor(d.styleIdx)))
        } catch (e) {
            console.warn("dotz: could not parse clock.json:", e)
        }
    }

    function savePrefs() {
        if (!root.prefsLoaded) return
        try {
            prefsFile.setText(JSON.stringify({
                use24h: root.use24h,
                showSec: root.showSec,
                styleIdx: root.styleIdx
            }, null, 2))
        } catch (e) {
            console.warn("dotz: failed saving clock.json:", e)
        }
    }

    function toggle24h() {
        root.use24h = !root.use24h
        root.savePrefs()
    }

    function toggleSec() {
        root.showSec = !root.showSec
        root.savePrefs()
    }

    function cycleStyle() {
        root.styleIdx = (root.styleIdx + 1) % 3
        root.savePrefs()
    }

    function setStyle(idx) {
        const next = Math.max(0, Math.min(2, Math.floor(Number(idx) || 0)))
        if (root.styleIdx === next) return
        root.styleIdx = next
        root.savePrefs()
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.prefsDir])
        if (!root.prefsLoaded) root.loadPrefs()
    }

    // Wall-clock-aligned tick: 1s when seconds needed, 60s rollover otherwise (60x fewer wakeups!)
    Timer {
        id: clockTick
        interval: 1000
        running: true
        repeat: false
        onTriggered: {
            const d = new Date()
            root.now = d
            interval = root.needSeconds
                ? Math.max(50, 1015 - (d.getTime() % 1000))
                : Math.max(50, 60015 - (d.getTime() % 60000))
            restart()
        }
        Component.onCompleted: {
            const ms = Date.now()
            interval = root.needSeconds
                ? Math.max(50, 1015 - (ms % 1000))
                : Math.max(50, 60015 - (ms % 60000))
        }
    }
}
