import QtQuick
import qs.theme
import qs.services

// Raycast-style searchable Ctrl+K Universal Action Panel for any Spotlight/Clipboard item.
Rectangle {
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
    color: Theme.surfaceDark
    border.color: Theme.gold
    border.width: 2
    radius: Theme.chromeIsSlanted ? 0 : 8
    width: 300
    height: Math.min(340, 48 + Math.max(1, filtered.length) * 32 + 10)

    Rectangle {
        id: searchBox
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 8
        height: 30
        color: Theme.ink
        border.color: Theme.gridLine
        border.width: 1

        TextInput {
            id: filterIn
            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
            verticalAlignment: Text.AlignVCenter
            color: Theme.white
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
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
            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Filter actions..."; color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
        }
    }

    ListView {
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: searchBox.bottom; anchors.bottom: parent.bottom
        anchors.margins: 8; anchors.topMargin: 4
        clip: true
        spacing: 2
        model: panel.filtered

        delegate: Rectangle {
            id: aRow
            required property var modelData
            required property int index
            readonly property bool sel: aRow.index === panel.selectedIndex || aM.containsMouse
            width: ListView.view ? ListView.view.width : 280
            height: 30
            radius: Theme.chromeIsSlanted ? 0 : 4
            color: aRow.sel ? Theme.blue : "transparent"

            Text {
                anchors.left: parent.left; anchors.leftMargin: 8
                anchors.right: hTxt.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: String(aRow.modelData.label || "")
                color: aRow.sel ? Theme.onAccent : Theme.uiText
                font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: aRow.sel
                elide: Text.ElideRight; textFormat: Text.PlainText
            }
            Text {
                id: hTxt
                anchors.right: parent.right; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: String(aRow.modelData.hint || "")
                color: aRow.sel ? Theme.gold : Theme.uiTextDim
                font.family: Theme.uiMonoFamily; font.pixelSize: 9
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
