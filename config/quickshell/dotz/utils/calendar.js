.pragma library

// Pure calendar & date-grid math (UTC DST-safe day-of-year, leap years, month grids).
// Zero QML or plugin dependencies; shared by all CalendarView surfaces.

var WEEKDAYS_SHORT = ["S", "M", "T", "W", "T", "F", "S"]
var MONTHS_FULL = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
]
var MONTHS_SHORT = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
]

function isLeapYear(year) {
    var y = Number(year) || 0
    return (y % 4 === 0 && y % 100 !== 0) || (y % 400 === 0)
}

function daysInMonth(year, month0) {
    var m = ((Number(month0) || 0) % 12 + 12) % 12
    var y = Number(year) || 2000
    if (m === 1) return isLeapYear(y) ? 29 : 28
    if (m === 3 || m === 5 || m === 8 || m === 10) return 30
    return 31
}

function daysInYear(year) {
    return isLeapYear(year) ? 366 : 365
}

// DST-safe 1-based UTC day of year (1..366)
function dayOfYear(year, month0, day) {
    var start = Date.UTC(year, 0, 1)
    var cur = Date.UTC(year, month0, day)
    return Math.floor((cur - start) / 86400000) + 1
}

function yearProgress(dateObj) {
    var d = dateObj || new Date()
    var y = d.getFullYear()
    var doy = dayOfYear(y, d.getMonth(), d.getDate())
    return {
        dayOfYear: doy,
        daysInYear: daysInYear(y),
        fraction: doy / daysInYear(y),
        percent: Math.round((doy / daysInYear(y)) * 100)
    }
}

function stepMonth(year, month0, delta) {
    var total = (Number(year) || 2000) * 12 + (Number(month0) || 0) + (Number(delta) || 0)
    var ny = Math.floor(total / 12)
    var nm = total - ny * 12
    return { year: ny, month0: nm }
}

// Returns 42 cells (6 weeks x 7 days) suitable for a fixed calendar grid.
function buildMonthGrid(year, month0, todayDate) {
    var y = Number(year) || 2000
    var m = ((Number(month0) || 0) % 12 + 12) % 12
    var firstDow = new Date(y, m, 1).getDay()
    var dim = daysInMonth(y, m)
    var prev = stepMonth(y, m, -1)
    var prevDim = daysInMonth(prev.year, prev.month0)
    var next = stepMonth(y, m, 1)

    var t = todayDate || new Date()
    var ty = t.getFullYear(), tm = t.getMonth(), td = t.getDate()

    var cells = []
    for (var i = 0; i < 42; i++) {
        var cy = y, cm = m, cd = 1, inMonth = true
        if (i < firstDow) {
            cy = prev.year; cm = prev.month0
            cd = prevDim - firstDow + i + 1
            inMonth = false
        } else if (i >= firstDow + dim) {
            cy = next.year; cm = next.month0
            cd = i - (firstDow + dim) + 1
            inMonth = false
        } else {
            cd = i - firstDow + 1
        }
        var key = cy + "-" + (cm + 1 < 10 ? "0" : "") + (cm + 1) + "-" + (cd < 10 ? "0" : "") + cd
        cells.push({
            year: cy,
            month0: cm,
            day: cd,
            key: key,
            inMonth: inMonth,
            isToday: (cy === ty && cm === tm && cd === td)
        })
    }
    return cells
}
