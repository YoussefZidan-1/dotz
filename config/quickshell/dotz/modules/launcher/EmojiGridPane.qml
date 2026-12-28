import QtQuick
import qs.theme
import qs.services

// Fast virtualized Emoji Grid (with Recent row!) and Kaomoji wrapped chip grid.
Item {
    id: root

    property var items: []
    property int selectedIndex: 0
    property bool isKaomoji: false

    signal itemHovered(int idx)
    signal itemActivated(int idx, bool directPaste)

    readonly property var hoveredItem: (selectedIndex >= 0 && selectedIndex < items.length) ? items[selectedIndex] : null

    GridView {
        id: eGrid
        visible: !root.isKaomoji
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: previewStrip.top
        anchors.bottomMargin: 6
        clip: true
        model: root.isKaomoji ? [] : root.items
        cellWidth: Math.max(46, Math.floor(width / Math.max(6, Math.floor(width / 50))))
        cellHeight: 46
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: eCell
            required property var modelData
            required property int index
            readonly property bool sel: eCell.index === root.selectedIndex
            width: eGrid.cellWidth
            height: eGrid.cellHeight

            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: Theme.chromeIsSlanted ? 0 : 8
                color: eCell.sel ? Theme.surfaceHover : (eCell.modelData.recent ? Qt.alpha(Theme.gold, 0.12) : "transparent")
                border.color: eCell.sel ? Theme.gold : (eCell.modelData.recent ? Qt.alpha(Theme.gold, 0.35) : "transparent")
                border.width: eCell.sel ? 1.5 : 1

                Text {
                    anchors.centerIn: parent
                    text: String(eCell.modelData.kind === "kaomoji" ? (eCell.modelData.kaomoji || "") : (eCell.modelData.emoji || ""))
                    font.pixelSize: eCell.modelData.kind === "kaomoji" ? 11 : 24
                    color: Theme.uiText
                    elide: Text.ElideRight
                    width: parent.width - 4
                    horizontalAlignment: Text.AlignHCenter
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.itemHovered(eCell.index)
                    onClicked: (m) => root.itemActivated(eCell.index, !!(m.modifiers & Qt.ShiftModifier))
                }
            }
        }
    }

    // Kaomoji wrapped chip grid
    Flickable {
        id: kFlick
        visible: root.isKaomoji
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: previewStrip.top
        anchors.bottomMargin: 6
        contentWidth: width
        contentHeight: kFlow.implicitHeight + 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Flow {
            id: kFlow
            width: parent.width
            spacing: 6

            Repeater {
                model: root.isKaomoji ? root.items : []
                Rectangle {
                    id: kChip
                    required property var modelData
                    required property int index
                    readonly property bool sel: kChip.index === root.selectedIndex
                    width: Math.min(kFlow.width, kTxt.implicitWidth + 20)
                    height: 30
                    radius: Theme.chromeIsSlanted ? 0 : 6
                    color: kChip.sel ? Theme.blue : Theme.surfaceDeep
                    border.color: kChip.sel ? Theme.gold : Theme.gridLine
                    border.width: kChip.sel ? 1.5 : 1

                    Text {
                        id: kTxt
                        anchors.centerIn: parent
                        text: String(kChip.modelData.kaomoji || kChip.modelData.name || "")
                        color: kChip.sel ? Theme.onAccent : Theme.uiText
                        font.pixelSize: 12
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.itemHovered(kChip.index)
                        onClicked: (m) => root.itemActivated(kChip.index, !!(m.modifiers & Qt.ShiftModifier))
                    }
                }
            }
        }
    }

    // Selected emoji/kaomoji name preview bar
    Rectangle {
        id: previewStrip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 28
        radius: Theme.chromeIsSlanted ? 0 : 6
        color: Theme.surfaceDeep
        border.color: Theme.gridLine
        border.width: 1

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: root.hoveredItem
                ? ((root.hoveredItem.emoji || root.hoveredItem.kaomoji || "") + "  " + (root.hoveredItem.name || "") + (root.hoveredItem.sub ? ("  ·  " + root.hoveredItem.sub) : ""))
                : "Hover or navigate with arrows · Enter copies · Shift+Enter pastes"
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }
}
