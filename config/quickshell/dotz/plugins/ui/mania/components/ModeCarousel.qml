import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.core.kit

// Sonic Mania interactive header carousel:
// - Fixed-position Left (<) and Right (>) slanted Mania cursor arrows so you
//   can rapid-click without ever moving the mouse!
// - Clicking the cobalt-blue hexagonal ManiaHeader title drops down an
//   expressive staggered stack of slanted mode bars sliding at different speeds.
Item {
    id: root

    property var items: []
    property string currentId: "home"
    property int fontSize: 44
    property real ribbonHeight: 44
    property real pointSize: 32
    property int toothCount: 6
    property bool dropdownOpen: false
    property int slideDir: 1

    signal picked(string id, int dir)

    readonly property int currentIndex: {
        for (let i = 0; i < items.length; i++) {
            if (items[i].id === currentId) return i
        }
        return 0
    }
    readonly property string currentLabel: {
        const it = items[currentIndex]
        return it ? it.label : "MAIN MENU"
    }

    // FIXED constant width so left/right arrows NEVER jump when title length changes!
    implicitWidth: 590
    implicitHeight: Math.max(84, headerObj.implicitHeight)
    z: dropdownOpen ? 50 : 10

    function prev() {
        if (items.length === 0) return
        root.dropdownOpen = false
        root.slideDir = -1
        const idx = (currentIndex - 1 + items.length) % items.length
        headerSlide.restart()
        root.picked(items[idx].id, -1)
    }

    function next() {
        if (items.length === 0) return
        root.dropdownOpen = false
        root.slideDir = 1
        const idx = (currentIndex + 1) % items.length
        headerSlide.restart()
        root.picked(items[idx].id, 1)
    }

    function select(id) {
        let targetIdx = 0
        for (let i = 0; i < items.length; i++) {
            if (items[i].id === id) { targetIdx = i; break }
        }
        root.slideDir = targetIdx >= currentIndex ? 1 : -1
        root.dropdownOpen = false
        if (id !== currentId) {
            headerSlide.restart()
            root.picked(id, root.slideDir)
        }
    }

    function toggleDropdown() {
        root.dropdownOpen = !root.dropdownOpen
    }

    // FIXED Left cursor arrow (<) pinned to parent.left
    Item {
        id: leftArrow
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 46
        height: 46
        z: 3
        scale: lm.pressed ? 0.88 : (lm.containsMouse ? 1.12 : 1.0)
        Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.5; damping: 0.34 } }

        Slant {
            anchors.fill: parent
            anchors.margins: 2
            slant: 10
            fill: Theme.ink
            shadowVisible: true
            shadowColor: lm.containsMouse ? Theme.crimson : Theme.blue
            shadowX: 4
            shadowY: 4
            lift: lm.containsMouse ? 2.5 : 0

            Shape {
                anchors.centerIn: parent
                transform: Translate {
                    x: lm.containsMouse ? -3 : 0
                    Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.5; damping: 0.32 } }
                }
                width: 16
                height: 20
                ShapePath {
                    fillColor: lm.containsMouse ? Theme.gold : Theme.white
                    strokeColor: Theme.ink
                    strokeWidth: 2
                    startX: 15; startY: 1
                    PathLine { x: 1; y: 10 }
                    PathLine { x: 15; y: 19 }
                    PathLine { x: 15; y: 1 }
                }
            }
        }

        MouseArea {
            id: lm
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.prev()
        }
    }

    // Clickable hexagonal ManiaHeader centered between the fixed arrows
    Item {
        id: headerWrap
        anchors.centerIn: parent
        width: headerObj.implicitWidth
        height: headerObj.implicitHeight
        z: 2

        property real shiftX: 0

        NumberAnimation {
            id: headerSlide
            target: headerWrap
            property: "shiftX"
            from: root.slideDir * 44
            to: 0
            duration: 240
            easing.type: Easing.OutBack
            easing.overshoot: 1.45
        }

        ManiaHeader {
            id: headerObj
            transform: Translate { x: headerWrap.shiftX }
            anchors.centerIn: parent
            text: root.currentLabel
            fontSize: root.fontSize
            ribbonHeight: root.ribbonHeight
            pointSize: root.pointSize
            toothCount: root.toothCount
            scale: hm.pressed ? 0.96 : (hm.containsMouse || root.dropdownOpen ? 1.04 : 1.0)
            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.34 } }
        }

        // Tiny downward chevron cue
        Slant {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -8
            width: 34
            height: 15
            slant: 6
            fill: root.dropdownOpen ? Theme.red : Theme.ink
            borderColor: Theme.ink
            borderWidth: 1.5
            shadowVisible: false

            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.dropdownOpen ? -1 : 0
                text: root.dropdownOpen ? "^" : "v"
                color: Theme.gold
                font.family: Theme.monoFamily
                font.pixelSize: 10
            }
        }

        MouseArea {
            id: hm
            anchors.fill: parent
            anchors.bottomMargin: -12
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleDropdown()
        }
    }

    // FIXED Right cursor arrow (>) pinned to parent.right
    Item {
        id: rightArrow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 46
        height: 46
        z: 3
        scale: rm.pressed ? 0.88 : (rm.containsMouse ? 1.12 : 1.0)
        Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.5; damping: 0.34 } }

        Slant {
            anchors.fill: parent
            anchors.margins: 2
            slant: 10
            fill: Theme.ink
            shadowVisible: true
            shadowColor: rm.containsMouse ? Theme.crimson : Theme.blue
            shadowX: 4
            shadowY: 4
            lift: rm.containsMouse ? 2.5 : 0

            Shape {
                anchors.centerIn: parent
                transform: Translate {
                    x: rm.containsMouse ? 3 : 0
                    Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.5; damping: 0.32 } }
                }
                width: 16
                height: 20
                ShapePath {
                    fillColor: rm.containsMouse ? Theme.gold : Theme.white
                    strokeColor: Theme.ink
                    strokeWidth: 2
                    startX: 1; startY: 1
                    PathLine { x: 15; y: 10 }
                    PathLine { x: 1; y: 19 }
                    PathLine { x: 1; y: 1 }
                }
            }
        }

        MouseArea {
            id: rm
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.next()
        }
    }

    // Dynamic window-bounds click-catcher while dropdown is open (no hardcoded 4000x2000!)
    MouseArea {
        visible: root.dropdownOpen
        readonly property Item _host: root.parent ? root.parent : root
        x: _host ? root.mapFromItem(_host, 0, 0).x : 0
        y: _host ? root.mapFromItem(_host, 0, 0).y : 0
        width: _host ? Math.max(root.width, _host.width) : root.width
        height: _host ? Math.max(root.height, _host.height) : root.height
        z: 1
        onClicked: root.dropdownOpen = false
    }

    // Expressive staggered dropdown stack of slanted black Mania bars
    Item {
        id: dropContainer
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: 12
        width: 316
        height: root.items.length * 52 + 12
        z: 4
        visible: root.dropdownOpen || dropHideTimer.running

        property bool revealed: false

        Connections {
            target: root
            function onDropdownOpenChanged() {
                if (root.dropdownOpen) {
                    dropHideTimer.stop()
                    dropContainer.revealed = false
                    dropShowTimer.restart()
                } else {
                    dropShowTimer.stop()
                    dropContainer.revealed = false
                    dropHideTimer.restart()
                }
            }
        }

        Timer {
            id: dropShowTimer
            interval: 16
            onTriggered: dropContainer.revealed = true
        }

        Timer {
            id: dropHideTimer
            interval: 260
        }

        Column {
            anchors.fill: parent
            spacing: 12

            Repeater {
                model: root.items
                Item {
                    id: dropItem
                    required property var modelData
                    required property int index
                    readonly property bool isCurrent: modelData.id === root.currentId
                    readonly property bool hovered: dm.containsMouse
                    readonly property bool showNow: dropContainer.revealed
                    readonly property real startOffset: (index % 2 === 0 ? -1 : 1) * (58 + index * 12)

                    width: dropContainer.width
                    height: 40
                    opacity: showNow ? 1.0 : 0.0
                    property real slideX: showNow ? (hovered ? 10 : (isCurrent ? 6 : 0)) : startOffset
                    property real shadowLagX: showNow ? (hovered ? 6 : (isCurrent ? 4 : 0)) : (startOffset * 1.4)

                    Behavior on slideX {
                        enabled: !Config.reducedMotion
                        NumberAnimation {
                            duration: 210 + dropItem.index * 24
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.25
                        }
                    }
                    Behavior on shadowLagX {
                        enabled: !Config.reducedMotion
                        NumberAnimation {
                            duration: 270 + dropItem.index * 28
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on opacity {
                        enabled: !Config.reducedMotion
                        NumberAnimation { duration: 150 + dropItem.index * 16; easing.type: Easing.OutCubic }
                    }

                    // Trailing crimson / blue offset shadow
                    Slant {
                        transform: Translate { x: dropItem.shadowLagX + 6; y: 6 }
                        width: parent.width - 12
                        height: 32
                        anchors.bottom: parent.bottom
                        slant: 14
                        fill: (dropItem.isCurrent || dropItem.hovered) ? Theme.crimson : Theme.blue
                        shadowVisible: false
                    }

                    // Solid black slanted mode bar
                    Slant {
                        id: dropBar
                        transform: Translate { x: dropItem.slideX }
                        width: parent.width - 12
                        height: 32
                        anchors.bottom: parent.bottom
                        slant: 14
                        fill: Theme.ink
                        borderColor: dropItem.isCurrent ? Theme.gold : Theme.ink
                        borderWidth: dropItem.isCurrent ? 2 : 0
                        shadowVisible: false
                    }

                    // Protruding 3D cutout mode title rising higher on hover/active
                    Row {
                        transform: Translate { x: dropItem.slideX }
                        anchors.horizontalCenter: dropBar.horizontalCenter
                        y: (dropItem.hovered || dropItem.isCurrent) ? (dropBar.y - implicitHeight * 0.58) : (dropBar.y - implicitHeight * 0.38)
                        spacing: 8
                        scale: dropItem.hovered ? 1.07 : 1.0
                        transformOrigin: Item.Bottom
                        Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.34 } }
                        Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.32 } }

                        CutoutText {
                            visible: dropItem.isCurrent || dropItem.hovered
                            text: ">"
                            color: Theme.gold
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2
                            shadowX: 1
                            shadowY: 1.5
                            shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: 18
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        CutoutText {
                            text: dropItem.modelData.label
                            color: (dropItem.isCurrent || dropItem.hovered) ? Theme.gold : Theme.white
                            bottomColor: (dropItem.isCurrent || dropItem.hovered) ? Theme.goldDeep : "transparent"
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2.6
                            shadowX: 2
                            shadowY: 2.5
                            shadowSteps: 2
                            font.family: Theme.displayFamily
                            font.pixelSize: 21
                            font.weight: Theme.weightHeavy
                            font.letterSpacing: 1.4
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: dm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.select(dropItem.modelData.id)
                    }
                }
            }
        }
    }
}
