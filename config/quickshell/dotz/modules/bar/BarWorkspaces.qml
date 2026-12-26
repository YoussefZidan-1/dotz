import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Left-side workspace selector pills with smooth flicker-free transitions,
// hard maxWidth clamp (never overlaps the centered Clock!), and customizable
// styles:
//   - "number"     : classic slanted cutout number
//   - "icon"       : focused/main app icon (number fallback on empty workspace)
//   - "halfIcon"   : arcade split-cut — cutout number + slanted half-peek app icon
//   - "numberIcon" : full app icon next to cutout number
// Plus optional `bar.workspaceShowTitle` that smoothly grows the active chip!
Item {
    id: root

    required property var workspaces
    property real maxWidth: 420

    readonly property string wsStyle: Config.barWorkspaceStyle
    readonly property bool showTitle: Config.barWorkspaceShowTitle
    readonly property int titleMaxW: Math.max(80, Math.min(280, Config.barWorkspaceTitleMaxWidth))

    // Stable in-place ListModel so jumping empty <-> filled never destroys/flickers existing chips!
    ListModel { id: wsModel }
    property var _metaCache: ({})
    property int _metaTick: 0

    implicitHeight: 46
    implicitWidth: Math.min(root.maxWidth, wsRow.implicitWidth)
    width: Math.min(root.maxWidth, Math.max(0, wsRow.width))
    height: 46
    clip: true

    function _lookupIconForClass(cls) {
        const key = String(cls || "").trim()
        if (!key) return ""
        const low = key.toLowerCase()
        if (root._metaCache[low] !== undefined) return root._metaCache[low]
        let found = ""
        try {
            const entry = DesktopEntries.heuristicLookup(key)
            if (entry && entry.icon) found = Quickshell.iconPath(entry.icon, "")
        } catch (e) {}
        if (!found) {
            const p = Quickshell.iconPath(low, "")
            if (p) found = p
        }
        const keys = Object.keys(root._metaCache)
        if (keys.length >= 128) root._metaCache = ({})
        root._metaCache[low] = found
        return found
    }

    function _infoForWorkspace(wsId) {
        const _t = root._metaTick
        const tops = Hyprland.toplevels ? Hyprland.toplevels.values : []
        let fallback = null
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i]
            if (!t || !t.workspace || t.workspace.id !== wsId) continue
            if (t.activated) {
                const ipc = t.lastIpcObject || ({})
                const cls = String(ipc.class || ipc.initialClass || t.title || "")
                return { title: String(t.title || cls), icon: root._lookupIconForClass(cls), hasWin: true }
            }
            if (!fallback) fallback = t
        }
        if (fallback) {
            const ipc = fallback.lastIpcObject || ({})
            const cls = String(ipc.class || ipc.initialClass || fallback.title || "")
            return { title: String(fallback.title || cls), icon: root._lookupIconForClass(cls), hasWin: true }
        }
        return { title: "", icon: "", hasWin: false }
    }

    function syncModel() {
        const list = root.workspaces || []
        const seen = ({})
        // Update existing / insert in sorted order (in-place = zero delegate recreation flicker!)
        for (let i = 0; i < list.length; i++) {
            const w = list[i]
            const wid = Number(w.id)
            seen[wid] = true
            const isSpecial = Boolean(w.isSpecial || String(w.name || "").startsWith("special:"))
            const label = isSpecial
                ? String(w.name || "").replace(/^special:/, "S:").toUpperCase()
                : String(w.name || wid)
            const active = Boolean(w.focused || w.active)
            const urgent = Boolean(w.urgent)
            const info = root._infoForWorkspace(wid)

            let existingIdx = -1
            for (let j = i; j < wsModel.count; j++) {
                if (wsModel.get(j).wsId === wid) { existingIdx = j; break }
            }
            if (existingIdx >= 0) {
                if (existingIdx !== i) wsModel.move(existingIdx, i, 1)
                const cur = wsModel.get(i)
                if (cur.label !== label) wsModel.setProperty(i, "label", label)
                if (cur.active !== active) wsModel.setProperty(i, "active", active)
                if (cur.urgent !== urgent) wsModel.setProperty(i, "urgent", urgent)
                if (cur.isSpecial !== isSpecial) wsModel.setProperty(i, "isSpecial", isSpecial)
                if (cur.winIcon !== info.icon) wsModel.setProperty(i, "winIcon", info.icon)
                if (cur.winTitle !== info.title) wsModel.setProperty(i, "winTitle", info.title)
                if (cur.hasWin !== info.hasWin) wsModel.setProperty(i, "hasWin", info.hasWin)
            } else {
                wsModel.insert(i, {
                    wsId: wid,
                    label: label,
                    active: active,
                    urgent: urgent,
                    isSpecial: isSpecial,
                    winIcon: info.icon,
                    winTitle: info.title,
                    hasWin: info.hasWin
                })
            }
        }
        // Remove workspaces that no longer exist
        for (let k = wsModel.count - 1; k >= 0; k--) {
            if (!seen[wsModel.get(k).wsId]) wsModel.remove(k)
        }
    }

    onWorkspacesChanged: syncModel()
    Component.onCompleted: syncModel()

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (!ev) return
            const n = String(ev.name || "")
            if (n.indexOf("window") >= 0 || n.indexOf("workspace") >= 0 || n === "closewindow" || n === "openwindow") {
                wsSyncDebounce.restart()
            }
        }
    }

    Timer {
        id: wsSyncDebounce
        interval: 45
        onTriggered: {
            root._metaTick++
            root.syncModel()
        }
    }

    // Reserve title budget strictly after accounting for all other workspace chips!
    readonly property real titleBudget: {
        let baseUsed = 0
        for (let i = 0; i < wsModel.count; i++) {
            const row = wsModel.get(i)
            const hasIcon = root.wsStyle !== "number" && row.winIcon.length > 0
            const wBase = (root.wsStyle === "numberIcon" && hasIcon) ? 62
                : ((root.wsStyle === "halfIcon" && hasIcon) ? 52 : 42)
            baseUsed += wBase + wsRow.spacing
        }
        return Math.max(0, Math.min(root.titleMaxW, root.maxWidth - baseUsed - 4))
    }

    Row {
        id: wsRow
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        add: Transition {
            enabled: !Config.reducedMotion
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 170; easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; from: 0.85; to: 1.0; duration: 200; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        }
        move: Transition {
            enabled: !Config.reducedMotion
            NumberAnimation { properties: "x"; duration: 210; easing.type: Easing.OutCubic }
        }

        Repeater {
            model: wsModel
            Item {
                id: wsWrap
                required property int wsId
                required property string label
                required property bool active
                required property bool urgent
                required property bool isSpecial
                required property string winIcon
                required property string winTitle
                required property bool hasWin

                readonly property bool elevated: active || wsMouse.containsMouse
                readonly property bool hasIcon: winIcon.length > 0
                readonly property bool useIconOnly: root.wsStyle === "icon" && hasIcon
                readonly property bool useHalfIcon: root.wsStyle === "halfIcon" && hasIcon
                readonly property bool useNumIcon: root.wsStyle === "numberIcon" && hasIcon
                readonly property bool expandingTitle: root.showTitle && active && winTitle.length > 0 && root.titleBudget >= 48
                readonly property real titleW: expandingTitle ? Math.min(root.titleBudget, titleMeasure.implicitWidth + 14) : 0
                readonly property real baseW: useNumIcon
                    ? Math.max(62, wsNum.implicitWidth + 46)
                    : (useHalfIcon ? Math.max(52, wsNum.implicitWidth + 36) : Math.max(42, Math.min(96, wsNum.implicitWidth + 24)))

                width: baseW + titleW
                height: 46

                Behavior on width {
                    enabled: !Config.reducedMotion
                    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                }

                // Hidden width measurer for smooth active-title chip expansion
                Text {
                    id: titleMeasure
                    visible: false
                    text: wsWrap.winTitle
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                    font.bold: true
                }

                Slant {
                    id: wsBar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    height: 28
                    slant: 10
                    fill: wsWrap.urgent ? Theme.red : (wsWrap.isSpecial ? Theme.blue : Theme.ink)
                    borderColor: wsWrap.isSpecial ? Theme.cyan : (wsWrap.elevated && Theme.isDark ? Theme.gold : Theme.ink)
                    borderWidth: (wsWrap.isSpecial || (wsWrap.elevated && Theme.isDark)) ? 1.5 : 0
                    shadowVisible: wsWrap.elevated || wsWrap.urgent
                    shadowColor: wsWrap.urgent ? Theme.gold : Theme.crimson
                    shadowX: 4
                    shadowY: 4
                    lift: wsWrap.elevated ? 2.5 : 0

                    // HALF-ICON mode: app icon peeks dramatically out of the right side of the chip!
                    Item {
                        visible: wsWrap.useHalfIcon && !wsWrap.expandingTitle
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 24
                        clip: true

                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 6
                            source: wsWrap.winIcon
                            implicitSize: 24
                            opacity: wsWrap.elevated ? 0.96 : 0.72
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        // Subtle dark fade blending the icon cleanly behind the cutout number
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 10
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: wsWrap.urgent ? Theme.red : (wsWrap.isSpecial ? Theme.blue : Theme.ink) }
                                GradientStop { position: 1.0; color: "transparent" }
                            }
                        }
                    }

                    // Active window title smoothly revealed when chip grows!
                    Text {
                        id: titleTxt
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: wsWrap.baseW - 2
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        opacity: wsWrap.expandingTitle ? 1.0 : 0.0
                        visible: opacity > 0.02
                        text: wsWrap.winTitle
                        elide: Text.ElideRight
                        color: wsWrap.elevated ? Theme.gold : Theme.white
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: true
                        textFormat: Text.PlainText

                        Behavior on opacity {
                            enabled: !Config.reducedMotion
                            NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                        }
                    }
                }

                // Full icon mode (centered inside chip, pops on active/hover!)
                IconImage {
                    visible: wsWrap.useIconOnly
                    anchors.horizontalCenter: wsWrap.expandingTitle ? undefined : parent.horizontalCenter
                    x: wsWrap.expandingTitle ? 12 : 0
                    anchors.horizontalCenterOffset: wsWrap.expandingTitle ? 0 : -wsBar.lift
                    y: wsWrap.elevated ? (wsBar.y - 4) : (wsBar.y + 4)
                    scale: wsWrap.elevated ? 1.15 : 1.0
                    source: wsWrap.winIcon
                    implicitSize: 20

                    Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.34 } }
                    Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.32 } }
                }

                // Small icon beside number (numberIcon mode)
                IconImage {
                    visible: wsWrap.useNumIcon
                    x: wsWrap.baseW - 30 - (wsWrap.elevated ? wsBar.lift : 0)
                    y: wsBar.y + 5
                    source: wsWrap.winIcon
                    implicitSize: 18
                    scale: wsWrap.elevated ? 1.08 : 1.0
                    Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.32 } }
                }

                // 3D cutout workspace number (always hidden in pure icon-only mode when app icon exists)
                CutoutText {
                    id: wsNum
                    visible: !wsWrap.useIconOnly
                    x: (wsWrap.useHalfIcon || wsWrap.useNumIcon || wsWrap.expandingTitle)
                        ? (13 - wsBar.lift)
                        : ((wsWrap.baseW - implicitWidth) / 2 - wsBar.lift)
                    y: wsWrap.elevated ? (wsBar.y - implicitHeight * 0.62) : (wsBar.y - implicitHeight * 0.40)
                    scale: wsWrap.elevated ? 1.12 : 1.0
                    transformOrigin: Item.Bottom
                    text: wsWrap.label
                    color: wsWrap.elevated ? Theme.gold : Theme.white
                    bottomColor: wsWrap.elevated ? Theme.goldDeep : "transparent"
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2.5
                    shadowX: 1.5
                    shadowY: 2.5
                    shadowSteps: 2
                    font.family: Theme.logoFamily
                    font.pixelSize: 24

                    Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.34 } }
                    Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.32 } }
                }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.focusWorkspace(wsWrap.wsId)
                }
            }
        }
    }
}
