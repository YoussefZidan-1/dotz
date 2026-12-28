import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import "../../utils/clipUtils.js" as ClipUtils

// Expressive Sonic Mania Two-Pane Clipboard Studio List:
//   - Inline Slant section headers (PASTE STACK, PINNED & VAULT, TODAY, YESTERDAY, EARLIER)
//   - Diagonal Slant cards with spring kick-right, lift, offset shadows & animated whip-out delete
//   - Rich visual lead slot (clamped 96x96 thumb, favicon w/ darkIcon backing, color swatch, PixelIcon)
//   - Bold Mania hover/selection quick rail (Star, +Q Stack, Edit, Lock, Delete)
//   - Zero Canvas FBOs, zero scroll stagger thrash, URI-encoded file:// URLs, guarded booleans
Item {
    id: root

    property var items: []
    property int selectedIndex: 0
    property bool suppressStagger: false

    signal rowHovered(int idx)
    signal rowClicked(int idx, bool directPaste)
    signal requestLock(int id, string mode)
    signal requestEdit(int id)

    function groupLabel(row) {
        if (!row) return ""
        if (row.stackPos && row.stackPos > 0) return "PASTE STACK"
        if (row.favorite || row.locked) return "PINNED & VAULT"
        const ts = Number(row.timestamp) || 0
        if (ts <= 0) return "EARLIER"
        const d = new Date(ts)
        const now = new Date()
        const dk = d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate()
        const tk = now.getFullYear() + "-" + now.getMonth() + "-" + now.getDate()
        if (dk === tk) return "TODAY"
        const y = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1)
        const yk = y.getFullYear() + "-" + y.getMonth() + "-" + y.getDate()
        if (dk === yk) return "YESTERDAY"
        return "EARLIER"
    }

    onSelectedIndexChanged: {
        if (root.selectedIndex >= 0 && root.selectedIndex < lv.count) {
            lv.positionViewAtIndex(root.selectedIndex, ListView.Contain)
        }
    }

    ManiaScrollBar { flick: lv }

    ListView {
        id: lv
        anchors.fill: parent
        clip: true
        spacing: 8
        model: root.items
        currentIndex: root.selectedIndex
        cacheBuffer: 80
        boundsBehavior: Flickable.StopAtBounds
        header: Item { height: 6 }
        footer: Item { height: 8 }

        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.94; to: 1.0; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
            }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: 180; easing.type: Easing.OutCubic }
        }

        delegate: Column {
            id: wrap
            required property var modelData
            required property int index
            readonly property string myGroup: root.groupLabel(wrap.modelData)
            readonly property string prevGroup: wrap.index > 0 ? root.groupLabel(root.items[wrap.index - 1]) : ""
            readonly property bool showHeader: myGroup !== prevGroup
            readonly property bool elevated: wrap.index === root.selectedIndex || rowM.containsMouse
            readonly property bool lockedMasked: !!wrap.modelData.locked && !wrap.modelData.unlocked
            readonly property bool isDiffMark: Clipboard.diffMarkId === wrap.modelData.id
            width: lv.width
            spacing: 4

            property bool rowShown: Config.reducedMotion || root.suppressStagger
            property bool rowExiting: false
            property real exitX: 0
            property real exitScale: 1.0
            property real exitOp: 1.0

            function deleteAnimated() {
                if (wrap.rowExiting) return
                wrap.rowExiting = true
                clipExitAnim.start()
            }

            Timer {
                interval: Math.min(wrap.index, 6) * 26
                running: !Config.reducedMotion && !root.suppressStagger && !wrap.rowShown
                onTriggered: wrap.rowShown = true
            }

            SequentialAnimation {
                id: clipExitAnim
                ParallelAnimation {
                    NumberAnimation { target: wrap; property: "exitX"; to: -12; duration: 65; easing.type: Easing.OutCubic }
                    NumberAnimation { target: wrap; property: "exitScale"; to: 1.02; duration: 65; easing.type: Easing.OutCubic }
                }
                ParallelAnimation {
                    NumberAnimation { target: wrap; property: "exitX"; to: wrap.width * 0.45; duration: 195; easing.type: Easing.InCubic }
                    NumberAnimation { target: wrap; property: "exitScale"; to: 0.90; duration: 195; easing.type: Easing.InCubic }
                    NumberAnimation { target: wrap; property: "exitOp"; to: 0; duration: 175; easing.type: Easing.InQuad }
                }
                ScriptAction {
                    script: Clipboard.removeEntry(wrap.modelData.id)
                }
            }

            opacity: rowExiting ? exitOp : (rowShown ? 1.0 : 0.0)
            scale: rowExiting ? exitScale : 1.0
            transformOrigin: Item.Center
            transform: Translate {
                x: wrap.rowExiting ? wrap.exitX : (wrap.rowShown ? 0 : -24)
                Behavior on x {
                    enabled: !Config.reducedMotion && !wrap.rowExiting
                    NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
                }
            }
            Behavior on opacity {
                enabled: !Config.reducedMotion && !wrap.rowExiting
                NumberAnimation { duration: 165; easing.type: Easing.OutCubic }
            }

            // Mania Slant section header
            Item {
                visible: wrap.showHeader
                width: wrap.width
                height: wrap.index === 0 ? 22 : 28

                Slant {
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.bottom: parent.bottom
                    width: grpTxt.implicitWidth + 16
                    height: 18
                    slant: 6
                    fill: wrap.myGroup === "PASTE STACK" ? Theme.gold : (wrap.myGroup === "PINNED & VAULT" ? Theme.crimson : Theme.ink)
                    borderColor: wrap.myGroup === "PASTE STACK" ? Theme.ink : Theme.gold
                    borderWidth: 1.5
                    shadowVisible: false

                    Text {
                        id: grpTxt
                        anchors.centerIn: parent
                        text: wrap.myGroup
                        color: wrap.myGroup === "PASTE STACK" ? Theme.ink : Theme.gold
                        font.family: Theme.monoFamily
                        font.pixelSize: 9
                        font.bold: true
                    }
                }
            }

            // Slant Clipboard Card
            Item {
                width: wrap.width
                height: !!wrap.modelData.isImage ? 62 : 56

                Slant {
                    id: card
                    x: wrap.elevated ? 10 : 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: wrap.width - 18
                    height: !!wrap.modelData.isImage ? 54 : 48
                    slant: 12
                    fill: wrap.elevated ? Theme.blue : Theme.ink
                    borderColor: wrap.isDiffMark ? Theme.green
                        : (wrap.lockedMasked ? Theme.red
                        : (!!wrap.modelData.favorite ? Theme.gold
                        : (wrap.elevated ? Theme.gold : (!!wrap.modelData.sensitive ? Theme.red : Theme.ink))))
                    borderWidth: (wrap.elevated || wrap.isDiffMark || !!wrap.modelData.favorite || !!wrap.modelData.locked || !!wrap.modelData.sensitive) ? 2.5 : 0
                    shadowVisible: wrap.elevated || wrap.isDiffMark
                    shadowColor: wrap.isDiffMark ? Theme.green : (!!wrap.modelData.favorite ? Theme.gold : Theme.crimson)
                    shadowX: 5
                    shadowY: 5
                    lift: wrap.elevated ? 2 : 0
                    padLeft: 14
                    padRight: 10

                    Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.36 } }

                    // Stack number badge
                    Rectangle {
                        id: stackBadge
                        visible: !!(wrap.modelData.stackPos > 0)
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20; height: 20; radius: 10
                        color: Theme.gold
                        border.color: Theme.ink; border.width: 1.5
                        Text {
                            anchors.centerIn: parent
                            text: String(wrap.modelData.stackPos || "")
                            color: Theme.ink
                            font.family: Theme.displayFamily
                            font.pixelSize: 10
                        }
                    }

                    // Lead visual slot
                    Item {
                        id: lead
                        anchors.left: stackBadge.visible ? stackBadge.right : parent.left
                        anchors.leftMargin: stackBadge.visible ? 8 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: !!wrap.modelData.isImage ? 42 : 30
                        height: !!wrap.modelData.isImage ? 38 : 30

                        ClippingRectangle {
                            visible: !!wrap.modelData.isImage && !wrap.lockedMasked
                            anchors.fill: parent
                            radius: 5
                            color: Theme.ink
                            border.color: wrap.elevated ? Theme.gold : Theme.green
                            border.width: 2
                            contentInsideBorder: true

                            Image {
                                anchors.fill: parent
                                source: (!!wrap.modelData.isImage && wrap.modelData.thumbPath) ? PluginManager.fileUrl(wrap.modelData.thumbPath) : ""
                                sourceSize.width: 96; sourceSize.height: 96
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true; cache: true
                            }
                        }

                        Rectangle {
                            visible: !!wrap.modelData.isUrl && !wrap.lockedMasked
                            anchors.fill: parent
                            radius: 15
                            color: !!wrap.modelData.darkIcon ? Theme.white : Theme.tagFill
                            border.color: wrap.elevated ? Theme.gold : Theme.cyan
                            border.width: 2

                            Image {
                                id: favImg
                                visible: !!(wrap.modelData.previewPath) && status === Image.Ready
                                anchors.fill: parent; anchors.margins: 4
                                source: (!!wrap.modelData.isUrl && wrap.modelData.previewPath) ? PluginManager.fileUrl(wrap.modelData.previewPath) : ""
                                sourceSize.width: 64; sourceSize.height: 64
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true; cache: true
                                onStatusChanged: if (status === Image.Error && wrap.modelData.previewPath) Clipboard.markPreviewMissing(wrap.modelData.id)
                            }
                            Text {
                                visible: !favImg.visible
                                anchors.centerIn: parent
                                text: String(wrap.modelData.domain || "L").replace(/^www\./i, "").charAt(0).toUpperCase()
                                color: Theme.ink
                                font.family: Theme.displayFamily
                                font.pixelSize: 13
                            }
                        }

                        Rectangle {
                            visible: !wrap.lockedMasked && wrap.modelData.clipType === "color" && !!wrap.modelData.colorInfo
                            anchors.centerIn: parent
                            width: 28; height: 28; radius: 6
                            color: wrap.modelData.colorInfo ? wrap.modelData.colorInfo.hex : "transparent"
                            border.color: Theme.white; border.width: 2
                        }

                        PixelIcon {
                            visible: wrap.lockedMasked
                            anchors.centerIn: parent
                            kind: "lock"
                            size: 24
                            color: Theme.red
                            accentColor: Theme.crimson
                        }

                        PixelIcon {
                            visible: !wrap.lockedMasked && !wrap.modelData.isImage && !wrap.modelData.isUrl && wrap.modelData.clipType !== "color"
                            anchors.centerIn: parent
                            kind: !!wrap.modelData.favorite ? "star" : "clipboard"
                            size: 22
                            color: !!wrap.modelData.sensitive ? Theme.red
                                : (wrap.modelData.clipType === "code" || wrap.modelData.clipType === "json" || wrap.modelData.clipType === "jwt" ? Theme.cyan : Theme.gold)
                            accentColor: !!wrap.modelData.sensitive ? Theme.crimson
                                : (wrap.modelData.clipType === "code" || wrap.modelData.clipType === "json" || wrap.modelData.clipType === "jwt" ? Theme.blue : Theme.goldDeep)
                        }
                    }

                    // Title + metadata line
                    Column {
                        anchors.left: lead.right
                        anchors.leftMargin: 10
                        anchors.right: quickRail.visible ? quickRail.left : parent.right
                        anchors.rightMargin: quickRail.visible ? 8 : 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: {
                                if (wrap.lockedMasked) return "••••••••  LOCKED"
                                if (!!wrap.modelData.isImage) {
                                    const o = String(wrap.modelData.ocrText || "").replace(/\s+/g, " ").trim()
                                    return o.length > 0 ? o : ((wrap.modelData.imgWidth && wrap.modelData.imgHeight ? (wrap.modelData.imgWidth + "×" + wrap.modelData.imgHeight + " ") : "") + (wrap.modelData.imgFormat || "IMAGE"))
                                }
                                if (!!wrap.modelData.isUrl && wrap.modelData.linkTitle) return String(wrap.modelData.linkTitle)
                                if (wrap.modelData.clipType === "color" && wrap.modelData.colorInfo) return String(wrap.modelData.colorInfo.hex)
                                return String(wrap.modelData.text || "").replace(/\s+/g, " ").trim()
                            }
                            color: wrap.lockedMasked ? Theme.gold : (wrap.elevated ? Theme.gold : Theme.white)
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 12
                            font.bold: true
                        }

                        Row {
                            width: parent.width
                            spacing: 6
                            Text {
                                text: {
                                    const rel = wrap.modelData.timestamp > 0 ? ClipUtils.relativeTime(wrap.modelData.timestamp, Date.now()) : String(wrap.modelData.stamp || "")
                                    if (wrap.lockedMasked) return rel + " · VAULT"
                                    if (!!wrap.modelData.isImage) return rel + " · " + ClipUtils.formatBytes(wrap.modelData.imgBytes) + (wrap.modelData.ocrText ? " · OCR" : "")
                                    if (!!wrap.modelData.isUrl) return rel + " · " + (wrap.modelData.domain || "LINK")
                                    if (!!wrap.modelData.sensitive) return "⚠ SECRET · " + rel
                                    if (wrap.modelData.clipType === "jwt") return "JWT · " + rel
                                    if (wrap.modelData.clipType === "epoch") return "EPOCH · " + rel
                                    if (wrap.modelData.codeLang) return wrap.modelData.codeLang + " · " + rel
                                    return rel
                                }
                                color: (!!wrap.modelData.sensitive || wrap.lockedMasked) ? Theme.red : (wrap.elevated ? Theme.gold : Theme.muted)
                                font.family: Theme.monoFamily
                                font.pixelSize: 9
                                font.bold: !!wrap.modelData.sensitive
                            }
                            Text {
                                visible: !!(wrap.modelData.tagsCsv)
                                text: "#" + String(wrap.modelData.tagsCsv || "").split(",").join(" #")
                                color: Theme.cyan
                                font.family: Theme.monoFamily
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Bold Mania hover/selection quick rail
                    Row {
                        id: quickRail
                        z: 10
                        visible: wrap.elevated
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Rectangle {
                            width: 24; height: 24; radius: 5
                            color: favM.containsMouse ? Theme.gold : (!!wrap.modelData.favorite ? Theme.gold : Theme.tagFill)
                            border.color: Theme.ink; border.width: 1.5
                            scale: favM.containsMouse ? 1.12 : 1.0
                            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6; damping: 0.34 } }
                            PixelIcon {
                                anchors.centerIn: parent; kind: "star"; size: 14
                                color: !!wrap.modelData.favorite ? Theme.ink : Theme.muted
                                accentColor: !!wrap.modelData.favorite ? Theme.goldDeep : Theme.tagFill
                            }
                            MouseArea { id: favM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.toggleFavorite(wrap.modelData.id) }
                        }
                        Rectangle {
                            width: 24; height: 24; radius: 5
                            color: qM.containsMouse ? Theme.gold : (wrap.modelData.stackPos > 0 ? Theme.gold : Theme.tagFill)
                            border.color: Theme.ink; border.width: 1.5
                            scale: qM.containsMouse ? 1.12 : 1.0
                            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6; damping: 0.34 } }
                            Text { anchors.centerIn: parent; text: "+Q"; color: (qM.containsMouse || wrap.modelData.stackPos > 0) ? Theme.ink : Theme.white; font.family: Theme.monoFamily; font.pixelSize: 8; font.bold: true }
                            MouseArea { id: qM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.toggleStack(wrap.modelData.id) }
                        }
                        Rectangle {
                            visible: !wrap.modelData.isImage && !wrap.lockedMasked
                            width: 24; height: 24; radius: 5
                            color: edM.containsMouse ? Theme.cyan : Theme.tagFill
                            border.color: Theme.ink; border.width: 1.5
                            scale: edM.containsMouse ? 1.12 : 1.0
                            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6; damping: 0.34 } }
                            Text { anchors.centerIn: parent; text: "✎"; color: edM.containsMouse ? Theme.ink : Theme.white; font.pixelSize: 11; font.bold: true }
                            MouseArea { id: edM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor; onClicked: root.requestEdit(wrap.modelData.id) }
                        }
                        Rectangle {
                            visible: !wrap.modelData.isImage
                            width: 24; height: 24; radius: 5
                            color: lkM.containsMouse ? Theme.cyan : (!!wrap.modelData.locked ? (!!wrap.modelData.unlocked ? Theme.green : Theme.red) : Theme.tagFill)
                            border.color: Theme.ink; border.width: 1.5
                            scale: lkM.containsMouse ? 1.12 : 1.0
                            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6; damping: 0.34 } }
                            PixelIcon {
                                anchors.centerIn: parent; kind: "lock"; size: 14
                                color: !!wrap.modelData.locked ? Theme.white : Theme.cyan
                                accentColor: !!wrap.modelData.locked ? Theme.gold : Theme.blue
                            }
                            MouseArea {
                                id: lkM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.requestLock(wrap.modelData.id, wrap.lockedMasked ? "unlock" : (!!wrap.modelData.locked ? "removelock" : "set"))
                            }
                        }
                        Rectangle {
                            visible: !wrap.lockedMasked
                            width: 22; height: 22; radius: 11
                            anchors.verticalCenter: parent.verticalCenter
                            color: dM.containsMouse ? Theme.gold : Theme.red
                            border.color: Theme.ink; border.width: 1.5
                            scale: dM.containsMouse ? 1.12 : 1.0
                            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6; damping: 0.34 } }
                            Text { anchors.centerIn: parent; text: "X"; color: Theme.ink; font.family: Theme.displayFamily; font.pixelSize: 10 }
                            MouseArea { id: dM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor; onClicked: wrap.deleteAnimated() }
                        }
                    }

                    MouseArea {
                        id: rowM
                        anchors.fill: parent
                        anchors.rightMargin: quickRail.visible ? (quickRail.width + 8) : 0
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.rowHovered(wrap.index)
                        onClicked: (m) => { if (!wrap.rowExiting) root.rowClicked(wrap.index, !!(m.modifiers & Qt.ShiftModifier)) }
                    }
                }
            }
        }
    }
}
