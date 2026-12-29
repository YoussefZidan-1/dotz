import QtQuick
import qs.theme
import qs.components

// Compact, searchable, expandable sub-menu picker for system assets
// (cursor themes, icon packs, GTK themes) so hundreds of installed items
// never dump into a giant chip wall. Supports inline visual previews.
Column {
    id: picker
    width: parent ? parent.width : 500
    spacing: 6

    required property string label
    property string hint: ""
    property string selected: ""
    property var items: []
    // "cursor" | "icon" | "gtk"
    property string previewMode: "gtk"
    property var previewMap: ({})
    property string accentColor: Theme.blue
    property bool expanded: false
    property string query: ""
    property int kbIndex: -1
    property bool showReset: false

    signal picked(string value)
    signal resetRequested()

    readonly property var filteredItems: {
        const list = picker.items || []
        const q = picker.query.trim().toLowerCase()
        if (!q) return list
        const out = []
        for (let i = 0; i < list.length; i++) {
            if (String(list[i]).toLowerCase().indexOf(q) !== -1) out.push(list[i])
        }
        return out
    }

    function isLightName(n) {
        const low = String(n || "").toLowerCase()
        return low.indexOf("light") !== -1 || low.indexOf("latte") !== -1 || low.indexOf("day") !== -1
    }

    // Header row: label + installed count
    Item {
        width: parent.width
        height: 18
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: picker.label
            color: Theme.white
            font.family: Theme.uiMonoFamily
            font.pixelSize: 12
            font.bold: true
        }
        Text {
            anchors.right: picker.showReset ? assetResetBtn.left : parent.right
            anchors.rightMargin: picker.showReset ? 8 : 0
            anchors.verticalCenter: parent.verticalCenter
            text: (picker.items ? picker.items.length : 0) + " INSTALLED"
            color: Theme.textDim
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
        }
        Text {
            id: assetResetBtn
            visible: picker.showReset
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "↺"
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 12
            MouseArea {
                anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                onClicked: picker.resetRequested()
            }
        }
    }

    Timer {
        id: collapseTimer
        interval: 160
        onTriggered: {
            if (!searchInput.activeFocus) picker.expanded = false
        }
    }

    Text {
        visible: picker.hint.length > 0
        width: parent.width
        wrapMode: Text.Wrap
        text: picker.hint
        color: Theme.textSub
        font.family: Theme.uiMonoFamily
        font.pixelSize: 10
    }

    // Trigger button showing active selection + live preview + chevron
    Rectangle {
        id: triggerBox
        width: parent.width
        height: 36
        color: triggerMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep
        border.color: picker.expanded ? Theme.gold : (triggerMouse.containsMouse ? Theme.cyan : Theme.gridLine)
        border.width: picker.expanded ? 2 : 1.5

        Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 100 } }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: chev.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            // Live inline preview badge for active selection
            Item {
                width: picker.previewMode === "gtk" ? 28 : 22
                height: 20
                anchors.verticalCenter: parent.verticalCenter

                // Icon folder SVG preview
                Image {
                    visible: picker.previewMode === "icon" && !!(picker.previewMap && picker.previewMap[picker.selected])
                    anchors.centerIn: parent
                    width: 20; height: 20
                    sourceSize.width: 20; sourceSize.height: 20
                    fillMode: Image.PreserveAspectFit
                    cache: false
                    source: (picker.previewMode === "icon" && picker.previewMap && picker.previewMap[picker.selected])
                        ? picker.previewMap[picker.selected] : ""
                }
                Text {
                    visible: picker.previewMode === "icon" && !(picker.previewMap && picker.previewMap[picker.selected])
                    anchors.centerIn: parent
                    text: "▣"
                    color: Theme.cyan
                    font.pixelSize: 14
                }

                // Real decoded Xcursor PNG / HyprCursor SVG preview on neutral slate tile
                Rectangle {
                    visible: picker.previewMode === "cursor"
                    anchors.fill: parent
                    color: "#2C354A"
                    border.color: Theme.cyan
                    border.width: 1
                    Image {
                        visible: !!(picker.previewMap && picker.previewMap[picker.selected])
                        anchors.centerIn: parent
                        width: 18; height: 18
                        sourceSize.width: 36; sourceSize.height: 36
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        cache: false
                        source: (picker.previewMode === "cursor" && picker.previewMap && picker.previewMap[picker.selected])
                            ? picker.previewMap[picker.selected] : ""
                    }
                    Text {
                        visible: !(picker.previewMap && picker.previewMap[picker.selected])
                        anchors.centerIn: parent
                        text: "↖"
                        color: Theme.gold
                        font.pixelSize: 13
                        font.bold: true
                    }
                }

                // GTK mini window chrome preview
                Rectangle {
                    visible: picker.previewMode === "gtk"
                    anchors.fill: parent
                    color: picker.isLightName(picker.selected) ? "#EFF1F5" : "#181C2C"
                    border.color: picker.accentColor
                    border.width: 1.5
                    Rectangle {
                        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                        height: 6
                        color: picker.isLightName(picker.selected) ? "#DCE0E8" : "#252B42"
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                        anchors.left: parent.left; anchors.leftMargin: 3
                        width: 10; height: 4
                        color: picker.accentColor
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: picker.selected || "Select..."
                color: Theme.gold
                font.family: Theme.uiMonoFamily
                font.pixelSize: 12
                font.bold: true
                elide: Text.ElideRight
            }

            Text {
                visible: picker.previewMode === "cursor" && triggerMouse.containsMouse
                anchors.verticalCenter: parent.verticalCenter
                text: "· LIVE CURSOR"
                color: Theme.textDim
                font.family: Theme.uiMonoFamily
                font.pixelSize: 9
            }
        }

        Text {
            id: chev
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: picker.expanded ? "▲" : "▼"
            color: picker.expanded ? Theme.gold : Theme.textSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
        }

        MouseArea {
            id: triggerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: picker.previewMode === "cursor" ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: {
                picker.expanded = !picker.expanded
                if (picker.expanded) {
                    picker.kbIndex = 0
                    searchInput.forceActiveFocus()
                }
            }
        }
    }

    // Expandable searchable dropdown list (bounded height so 1,000 items stay smooth!)
    Rectangle {
        id: drawer
        width: parent.width
        readonly property int rowH: 30
        readonly property int listH: Math.min(210, Math.max(36, picker.filteredItems.length * rowH))
        height: picker.expanded ? (40 + listH) : 0
        visible: height > 0
        clip: true
        color: Theme.surfaceDeep
        border.color: Theme.gold
        border.width: picker.expanded ? 1.5 : 0

        Behavior on height { enabled: !Config.reducedMotion; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        // Search bar
        Rectangle {
            id: searchBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 6
            height: 28
            color: Theme.ink
            border.color: searchInput.activeFocus ? Theme.cyan : Theme.gridLine
            border.width: 1

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "⌕"
                color: Theme.textDim
                font.pixelSize: 12
            }

            TextInput {
                id: searchInput
                anchors.left: parent.left; anchors.leftMargin: 26
                anchors.right: clearBtn.left; anchors.rightMargin: 6
                anchors.top: parent.top; anchors.bottom: parent.bottom
                verticalAlignment: Text.AlignVCenter
                color: Theme.uiText
                font.family: Theme.uiMonoFamily
                font.pixelSize: 11
                text: picker.query
                onTextChanged: {
                    picker.query = text
                    picker.kbIndex = picker.filteredItems.length > 0 ? 0 : -1
                }
                clip: true
                Keys.onEscapePressed: (ev) => {
                    picker.expanded = false
                    picker.query = ""
                    text = ""
                    ev.accepted = true
                }
                Keys.onDownPressed: (ev) => {
                    const n = picker.filteredItems.length
                    if (n > 0) {
                        picker.kbIndex = (picker.kbIndex + 1 + n) % n
                        listView.positionViewAtIndex(picker.kbIndex, ListView.Contain)
                    }
                    ev.accepted = true
                }
                Keys.onUpPressed: (ev) => {
                    const n = picker.filteredItems.length
                    if (n > 0) {
                        picker.kbIndex = (picker.kbIndex - 1 + n) % n
                        listView.positionViewAtIndex(picker.kbIndex, ListView.Contain)
                    }
                    ev.accepted = true
                }
                Keys.onReturnPressed: (ev) => {
                    const items = picker.filteredItems
                    if (picker.kbIndex >= 0 && picker.kbIndex < items.length) {
                        picker.picked(items[picker.kbIndex])
                        picker.expanded = false
                        text = ""
                        picker.query = ""
                    }
                    ev.accepted = true
                }
                onActiveFocusChanged: {
                    if (!activeFocus && picker.expanded) collapseTimer.restart()
                }

                Text {
                    visible: searchInput.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Search " + picker.label.toLowerCase() + "..."
                    color: Theme.textDim
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }
            }

            Text {
                id: clearBtn
                visible: picker.query.length > 0
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "✕"
                color: Theme.red
                font.pixelSize: 11
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { searchInput.text = ""; picker.query = "" }
                }
            }
        }

        ManiaScrollBar { flick: listView }

        // Scrollable virtualized ListView (handles hundreds/thousands of themes effortlessly!)
        ListView {
            id: listView
            anchors.top: searchBar.bottom
            anchors.topMargin: 4
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            anchors.bottomMargin: 4
            clip: true
            model: picker.filteredItems
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                required property string modelData
                required property int index
                readonly property bool isCurrent: picker.selected === modelData
                readonly property bool isKb: picker.kbIndex === index
                width: listView.width
                height: drawer.rowH
                color: isCurrent
                    ? Qt.alpha(Theme.blue, 0.42)
                    : ((rowMouse.containsMouse || isKb) ? Theme.surfaceHover : (index % 2 === 0 ? "transparent" : Qt.alpha(Theme.surfaceRow, 0.45)))
                border.color: isKb ? Theme.gold : "transparent"
                border.width: isKb ? 1 : 0

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: checkTxt.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // Per-row live preview
                    Item {
                        width: picker.previewMode === "gtk" ? 22 : 18
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            visible: picker.previewMode === "icon" && !!(picker.previewMap && picker.previewMap[modelData])
                            anchors.centerIn: parent
                            width: 16; height: 16
                            sourceSize.width: 16; sourceSize.height: 16
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                            source: (picker.previewMode === "icon" && picker.previewMap && picker.previewMap[modelData])
                                ? picker.previewMap[modelData] : ""
                        }

                        Rectangle {
                            visible: picker.previewMode === "cursor"
                            anchors.fill: parent
                            color: "#2C354A"
                            border.color: isCurrent ? Theme.gold : Theme.gridLine
                            border.width: 1
                            Image {
                                visible: !!(picker.previewMap && picker.previewMap[modelData])
                                anchors.centerIn: parent
                                width: 15; height: 15
                                sourceSize.width: 30; sourceSize.height: 30
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                asynchronous: true
                                cache: false
                                source: (picker.previewMode === "cursor" && picker.previewMap && picker.previewMap[modelData])
                                    ? picker.previewMap[modelData] : ""
                            }
                            Text {
                                visible: !(picker.previewMap && picker.previewMap[modelData])
                                anchors.centerIn: parent
                                text: "↖"
                                color: isCurrent ? Theme.gold : Theme.cyan
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }

                        Rectangle {
                            visible: picker.previewMode === "gtk"
                            anchors.fill: parent
                            color: picker.isLightName(modelData) ? "#EFF1F5" : "#181C2C"
                            border.color: isCurrent ? Theme.gold : Theme.gridLine
                            border.width: 1
                            Rectangle {
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                height: 4
                                color: picker.isLightName(modelData) ? "#CCD0DA" : "#283048"
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                                anchors.left: parent.left; anchors.leftMargin: 2
                                width: 8; height: 3
                                color: picker.accentColor
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData
                        color: isCurrent ? Theme.gold : Theme.white
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: isCurrent
                        elide: Text.ElideRight
                    }
                }

                Text {
                    id: checkTxt
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: isCurrent ? "✓" : ""
                    color: Theme.green
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 12
                    font.bold: true
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        picker.picked(modelData)
                        picker.expanded = false
                        searchInput.text = ""
                        picker.query = ""
                    }
                }
            }
        }

        Text {
            visible: picker.filteredItems.length === 0
            anchors.centerIn: listView
            text: "NO MATCHES FOR \"" + picker.query.toUpperCase() + "\""
            color: Theme.textDim
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
        }
    }
}
