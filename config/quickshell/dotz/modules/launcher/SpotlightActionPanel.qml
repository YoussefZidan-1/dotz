import QtQuick
import qs.theme
import qs.components
import qs.services

// Expressive Sonic Mania searchable Ctrl+K Universal Action Panel.
Item {
    id: panel

    property bool open: false
    property var actions: []
    property int selectedIndex: 0
    property string filterText: ""

    signal closed()
    signal executed(var act)

    readonly property var filtered: {
        const q = panel.filterText.trim().toLowerCase()
        if (!q) return panel.actions || []
        return (panel.actions || []).filter(a => String(a.label || "").toLowerCase().indexOf(q) >= 0)
    }

    onOpenChanged: {
        if (open) {
            panel.filterText = ""
            panel.selectedIndex = 0
            filterIn.text = ""
            Qt.callLater(() => filterIn.forceActiveFocus())
        }
    }

    visible: panel.open
    width: 312
    height: Math.min(340, 56 + Math.max(1, filtered.length) * 34 + 10)
    scale: panel.open ? 1.0 : 0.92
    opacity: panel.open ? 1.0 : 0.0
    transformOrigin: Item.BottomRight

    Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.36 } }
    Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 120 } }

    // Hard offset Mania shadow
    Rectangle {
        x: 5; y: 5
        width: parent.width; height: parent.height
        color: Theme.crimson
        border.color: Theme.ink; border.width: 2
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.ink
        border.color: Theme.gold
        border.width: 2.5

        Slant {
            id: searchBox
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 8
            height: 32
            slant: 8
            fill: Theme.canvas
            borderColor: Theme.ink
            borderWidth: 2
            shadowVisible: false
            padLeft: 10
            padRight: 10

            TextInput {
                id: filterIn
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                color: Theme.ink
                font.family: Theme.uiMonoFamily
                font.pixelSize: 12
                font.bold: true
                onTextChanged: { panel.filterText = text; panel.selectedIndex = 0 }
                Keys.onEscapePressed: panel.closed()
                Keys.onDownPressed: if (panel.filtered.length > 0) panel.selectedIndex = (panel.selectedIndex + 1) % panel.filtered.length
                Keys.onUpPressed: if (panel.filtered.length > 0) panel.selectedIndex = (panel.selectedIndex - 1 + panel.filtered.length) % panel.filtered.length
                Keys.onReturnPressed: {
                    if (panel.filtered.length > 0 && panel.selectedIndex < panel.filtered.length) {
                        const a = panel.filtered[panel.selectedIndex]
                        if (a && typeof a.run === "function") a.run()
                        panel.executed(a)
                        panel.closed()
                    }
                }
                Text {
                    visible: !parent.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: "FILTER ACTIONS..."
                    color: Theme.ink
                    opacity: 0.55
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                    font.bold: true
                }
            }
        }

        ListView {
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: searchBox.bottom; anchors.bottom: parent.bottom
            anchors.margins: 8; anchors.topMargin: 6
            clip: true
            spacing: 4
            model: panel.filtered

            delegate: Slant {
                id: aRow
                required property var modelData
                required property int index
                readonly property bool sel: aRow.index === panel.selectedIndex || aM.containsMouse
                width: ListView.view ? ListView.view.width - 4 : 290
                height: 30
                slant: 8
                fill: aRow.sel ? Theme.blue : Theme.tagFill
                borderColor: aRow.sel ? Theme.gold : Theme.ink
                borderWidth: aRow.sel ? 1.5 : 0
                shadowVisible: false
                padLeft: 10
                padRight: 10

                Text {
                    anchors.left: parent.left
                    anchors.right: hTxt.left; anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(aRow.modelData.label || "").toUpperCase()
                    color: aRow.sel ? Theme.gold : Theme.white
                    font.family: Theme.monoFamily; font.pixelSize: 10; font.bold: true
                    elide: Text.ElideRight; textFormat: Text.PlainText
                }
                Text {
                    id: hTxt
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(aRow.modelData.hint || "")
                    color: aRow.sel ? Theme.white : Theme.muted
                    font.family: Theme.monoFamily; font.pixelSize: 9
                }
                MouseArea {
                    id: aM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onEntered: panel.selectedIndex = aRow.index
                    onClicked: {
                        if (aRow.modelData && typeof aRow.modelData.run === "function") aRow.modelData.run()
                        panel.executed(aRow.modelData)
                        panel.closed()
                    }
                }
            }
        }
    }
}
