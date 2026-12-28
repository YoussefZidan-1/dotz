import QtQuick
import qs.theme
import qs.components
import qs.services

// Expressive Sonic Mania Visual Emoji Grid (with Recent row!) and Kaomoji Slant chip grid.
Item {
    id: root

    property var items: []
    property int selectedIndex: 0
    property bool isKaomoji: false

    signal itemHovered(int idx)
    signal itemActivated(int idx, bool directPaste)

    readonly property var hoveredItem: (selectedIndex >= 0 && selectedIndex < items.length) ? items[selectedIndex] : null

    ManiaScrollBar { flick: root.isKaomoji ? kFlick : eGrid }

    GridView {
        id: eGrid
        visible: !root.isKaomoji
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: previewStrip.top
        anchors.bottomMargin: 8
        clip: true
        model: root.isKaomoji ? [] : root.items
        cellWidth: Math.max(48, Math.floor(width / Math.max(6, Math.floor(width / 52))))
        cellHeight: 48
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: eCell
            required property var modelData
            required property int index
            readonly property bool sel: eCell.index === root.selectedIndex || eM.containsMouse
            width: eGrid.cellWidth
            height: eGrid.cellHeight

            // Pop shadow when selected
            Rectangle {
                visible: eCell.sel
                anchors.fill: cellBox
                anchors.leftMargin: 3
                anchors.topMargin: 3
                anchors.rightMargin: -3
                anchors.bottomMargin: -3
                color: Theme.crimson
                border.color: Theme.ink
                border.width: 1.5
            }

            Rectangle {
                id: cellBox
                anchors.fill: parent
                anchors.margins: 4
                radius: 0
                color: eCell.sel ? Theme.blue : (!!eCell.modelData.recent ? Qt.alpha(Theme.gold, 0.22) : Theme.ink)
                border.color: eCell.sel ? Theme.gold : (!!eCell.modelData.recent ? Theme.gold : Theme.gridLine)
                border.width: eCell.sel ? 2 : 1
                scale: eCell.sel ? 1.12 : 1.0
                z: eCell.sel ? 5 : 1

                Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.5; damping: 0.32 } }

                Text {
                    anchors.centerIn: parent
                    text: String(eCell.modelData.kind === "kaomoji" ? (eCell.modelData.kaomoji || "") : (eCell.modelData.emoji || ""))
                    font.pixelSize: eCell.modelData.kind === "kaomoji" ? 11 : 24
                    color: Theme.white
                    elide: Text.ElideRight
                    width: parent.width - 4
                    horizontalAlignment: Text.AlignHCenter
                }

                MouseArea {
                    id: eM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.itemHovered(eCell.index)
                    onClicked: (m) => root.itemActivated(eCell.index, !!(m.modifiers & Qt.ShiftModifier))
                }
            }
        }
    }

    // Kaomoji wrapped Slant chip grid
    Flickable {
        id: kFlick
        visible: root.isKaomoji
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: previewStrip.top
        anchors.bottomMargin: 8
        contentWidth: width
        contentHeight: kFlow.implicitHeight + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Flow {
            id: kFlow
            width: parent.width
            spacing: 8
            topPadding: 4
            leftPadding: 4

            Repeater {
                model: root.isKaomoji ? root.items : []
                Slant {
                    id: kChip
                    required property var modelData
                    required property int index
                    readonly property bool sel: kChip.index === root.selectedIndex || kM.containsMouse
                    width: Math.min(kFlow.width - 8, kTxt.implicitWidth + 24)
                    height: 30
                    slant: 8
                    fill: kChip.sel ? Theme.blue : Theme.ink
                    borderColor: kChip.sel ? Theme.gold : Theme.gridLine
                    borderWidth: kChip.sel ? 2 : 1
                    shadowVisible: kChip.sel
                    shadowColor: Theme.crimson
                    shadowX: 3
                    shadowY: 3
                    lift: kChip.sel ? 2 : 0
                    scale: kChip.sel ? 1.05 : 1.0
                    z: kChip.sel ? 5 : 1

                    Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.34 } }

                    Text {
                        id: kTxt
                        anchors.centerIn: parent
                        text: String(kChip.modelData.kaomoji || kChip.modelData.name || "")
                        color: kChip.sel ? Theme.gold : Theme.white
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 12
                        font.bold: kChip.sel
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: kM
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

    // Selected emoji/kaomoji Mania preview bar
    Slant {
        id: previewStrip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 28
        slant: 8
        fill: Theme.ink
        borderColor: Theme.gold
        borderWidth: 1.5
        shadowVisible: false

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: root.hoveredItem
                ? ((root.hoveredItem.emoji || root.hoveredItem.kaomoji || "") + "  " + String(root.hoveredItem.name || "").toUpperCase() + (root.hoveredItem.sub ? ("  ·  " + root.hoveredItem.sub) : ""))
                : "ARROWS MOVE · ↵ COPY · ⇧↵ PASTE · ^↵ KEEP OPEN"
            color: root.hoveredItem ? Theme.gold : Theme.muted
            font.family: Theme.monoFamily
            font.pixelSize: 10
            font.bold: true
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }
}
