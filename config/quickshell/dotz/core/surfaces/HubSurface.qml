import QtQuick
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral tabbed productivity Hub surface hosting Calendar, Notes,
// Pomodoro, Clock/Alarms, and Media using core/kit. Zero cross-plugin imports!
DotzPanel {
    id: root

    property string tab: ShellState.dashboardTab || "calendar"
    readonly property var tabs: [
        { id: "calendar", label: "Calendar" },
        { id: "notes",    label: "Notes" },
        { id: "pomodoro", label: "Focus" },
        { id: "clock",    label: "Clock" },
        { id: "media",    label: "Media" }
    ]

    padding: 14
    implicitWidth: 600
    implicitHeight: 460

    Column {
        anchors.fill: parent
        spacing: 12

        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: root.tabs
                DotzButton {
                    required property var modelData
                    text: modelData.label
                    compact: true
                    active: root.tab === modelData.id
                    variant: root.tab === modelData.id ? "primary" : "default"
                    onClicked: {
                        root.tab = modelData.id
                        ShellState.dashboardTab = modelData.id
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: Math.max(120, parent.height - 40)

            CalendarView {
                visible: root.tab === "calendar"
                anchors.fill: parent
            }
            NotesView {
                visible: root.tab === "notes"
                anchors.fill: parent
            }
            PomodoroView {
                visible: root.tab === "pomodoro"
                anchors.fill: parent
            }
            ClockView {
                visible: root.tab === "clock"
                anchors.fill: parent
            }
            MediaView {
                visible: root.tab === "media"
                anchors.fill: parent
            }
        }
    }
}
