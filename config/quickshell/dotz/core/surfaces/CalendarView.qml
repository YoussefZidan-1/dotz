import QtQuick
import qs.theme
import qs.services
import qs.core.kit
import "../../utils/calendar.js" as Cal

// Skin-neutral Calendar surface powered by pure utils/calendar.js and core/kit.
Item {
    id: root

    property int viewYear: Time.now.getFullYear()
    property int viewMonth0: Time.now.getMonth()
    readonly property var cells: Cal.buildMonthGrid(root.viewYear, root.viewMonth0, Time.now)
    readonly property var yp: Cal.yearProgress(Time.now)

    implicitWidth: 420
    implicitHeight: mainCol.implicitHeight

    function step(delta) {
        const next = Cal.stepMonth(root.viewYear, root.viewMonth0, delta)
        root.viewYear = next.year
        root.viewMonth0 = next.month0
    }

    Column {
        id: mainCol
        width: parent.width
        spacing: 12

        // Header + Month navigation
        Item {
            width: parent.width
            height: 32

            Text {
                anchors.left: parent.left
                anchors.right: navRow.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: Cal.MONTHS_FULL[root.viewMonth0] + " " + root.viewYear
                color: Theme.uiText
                font.family: Theme.uiMonoFamily
                font.pixelSize: 16
                font.bold: true
                textFormat: Text.PlainText
            }

            Row {
                id: navRow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                DotzButton { text: "‹"; compact: true; onClicked: root.step(-1) }
                DotzButton {
                    text: "Today"
                    compact: true
                    variant: "ghost"
                    onClicked: {
                        root.viewYear = Time.now.getFullYear()
                        root.viewMonth0 = Time.now.getMonth()
                    }
                }
                DotzButton { text: "›"; compact: true; onClicked: root.step(1) }
            }
        }

        // Weekday labels
        Grid {
            width: parent.width
            columns: 7
            readonly property real cellW: width / 7
            Repeater {
                model: Cal.WEEKDAYS_SHORT
                Text {
                    required property string modelData
                    width: parent.cellW
                    height: 20
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    font.bold: true
                }
            }
        }

        // 42-cell month grid with mouse-wheel paging
        Grid {
            width: parent.width
            columns: 7
            rowSpacing: 4
            readonly property real cellW: width / 7

            Repeater {
                model: root.cells
                Rectangle {
                    required property var modelData
                    width: parent.cellW - 4
                    height: 30
                    radius: Theme.radius > 0 ? 6 : 0
                    color: modelData.isToday ? Theme.accent : (dayM.containsMouse ? Theme.surfaceHover : "transparent")
                    border.color: modelData.isToday ? Theme.secondary : "transparent"
                    border.width: modelData.isToday ? 1.5 : 0
                    opacity: modelData.inMonth ? 1.0 : 0.4

                    Text {
                        anchors.centerIn: parent
                        text: modelData.day
                        color: modelData.isToday ? Theme.onAccent : Theme.uiText
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: modelData.isToday
                    }

                    Rectangle {
                        visible: modelData.isToday && Alarms.hasEnabledAlarm
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        width: 4
                        height: 4
                        radius: Theme.radius > 0 ? 2 : 0
                        color: Theme.secondary
                    }

                    MouseArea {
                        id: dayM
                        anchors.fill: parent
                        hoverEnabled: true
                        onWheel: (ev) => root.step(ev.angleDelta.y > 0 ? -1 : 1)
                    }
                }
            }
        }

        // Year progress footer
        DotzCard {
            width: parent.width
            padding: 10
            Column {
                width: parent.width
                spacing: 6
                Item {
                    width: parent.width
                    height: 16
                    Text {
                        anchors.left: parent.left
                        text: "Day " + root.yp.dayOfYear + " of " + root.yp.daysInYear
                        color: Theme.uiTextSub
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                    }
                    Text {
                        anchors.right: parent.right
                        text: root.yp.percent + "% of year"
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
                DotzMeter {
                    width: parent.width
                    height: 8
                    value: root.yp.fraction
                    color: Theme.accent
                }
            }
        }
    }
}
