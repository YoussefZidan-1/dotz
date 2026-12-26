import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Left-side workspace selector pills with:
// - ZERO vertical clipping so 3D cutout numbers pop freely ABOVE the top bar edge!
// - Generous left/right breathing room so first/last chip slants & shadows never clip
// - Horizontal overflow clamp strictly left of the centered Clock pill
// - DesktopEntries appIconMap lookup (resolves e.g. "zen" -> "zen-browser" cleanly!)
// - Styles: "number" | "icon" | "halfIcon" | "numberIcon" + optional active title growth
Item {
    id: root

    required property var workspaces
    property real maxWidth: 420

    readonly property string wsStyle: Config.barWorkspaceStyle
    readonly property bool showTitle: Config.barWorkspaceShowTitle
    readonly property int titleMaxW: Math.max(80, Math.min(280, Config.barWorkspaceTitleMaxWidth))
    readonly property real sidePadL: 6
    readonly property real sidePadR: 16

    // Stable in-place ListModel so empty <-> filled switches never flicker/recreate chips
    ListModel { id: wsModel }
    property int _metaTick: 0

    // Proper DesktopEntries icon index (exact same proven lookup as TaskManager.qml!)
    readonly property var appIconMap: {
        const map = ({})
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : []
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            if (!a || !a.icon) continue
            const icon = String(a.icon)
            const idClean = String(a.id || "").toLowerCase().replace(/\.desktop$/, "")
            const nameLow = String(a.name || "").toLowerCase()
            if (idClean) {
                map[idClean] = icon
                const tail = idClean.split(".").pop()
                if (tail && tail.length >= 2 && !map[tail]) map[tail] = icon
            }
            if (nameLow && !map[nameLow]) map[nameLow] = icon
            if (a.startupClass) {
                const sc = String(a.startupClass).toLowerCase()
                if (!map[sc]) map[sc] = icon
            }
            if (a.command && a.command.length > 0) {
                const bin = String(a.command[0]).split("/").pop().toLowerCase()
                if (bin && !map[bin]) map[bin] = icon
            }
        }
        return map
    }

    implicitHeight: 46
    implicitWidth: Math.min(root.maxWidth, wsRow.implicitWidth + root.sidePadL + root.sidePadR)
    width: Math.min(root.maxWidth, Math.max(0, wsRow.width + root.sidePadL + root.sidePadR))
    height: 46
    // NEVER clip vertically — 3D cutout numbers pop out ABOVE the bar!
    clip: false

    function _lookupIconForClass(cls) {
        const raw = String(cls || "").trim()
        if (!raw) return ""
        const low = raw.toLowerCase()
        const m = root.appIconMap
        let iconName = m[low] || ""
        if (!iconName) {
            const base = low.replace(/-(bin|esr|wrapper|gui|app|electron)$/i, "")
            if (base && m[base]) iconName = m[base]
        }
        if (!iconName) {
            // Try exact dotted suffix (e.g. org.mozilla.firefox -> firefox)
            const tail = low.split(".").pop()
            if (tail && m[tail]) iconName = m[tail]
        }
        if (!iconName) {
            // Last resort: check if the raw class itself is a real theme icon (strictly no title fallback!)
            const direct = Quickshell.iconPath(low, true)
            return direct || ""
        }
        return Quickshell.iconPath(iconName, true) || ""
    }

    function _classForToplevel(t) {
        if (!t) return ""
        const ipc = t.lastIpcObject || ({})
        const c = String(ipc.class || ipc.initialClass || "").trim()
        if (c.length > 0) return c
        if (t.wayland && t.wayland.appId) return String(t.wayland.appId).trim()
        return ""
    }

    function _infoForWorkspace(wsId) {
        const _t = root._metaTick
        const tops = Hyprland.toplevels ? Hyprland.toplevels.values : []
        let fallback = null
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i]
            if (!t || !t.workspace || t.workspace.id !== wsId) continue
            if (t.activated) {
                const cls = root._classForToplevel(t)
                return { title: String(t.title || cls), icon: root._lookupIconForClass(cls), hasWin: true }
            }
            if (!fallback) fallback = t
        }
        if (fallback) {
            const cls = root._classForToplevel(fallback)
            return { title: String(fallback.title || cls), icon: root._lookupIconForClass(cls), hasWin: true }
        }
        return { title: "", icon: "", hasWin: false }
    }

    function syncModel() {
        const list = root.workspaces || []
        const seen = ({})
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
        for (let k = wsModel.count - 1; k >= 0; k--) {
            if (!seen[wsModel.get(k).wsId]) wsModel.remove(k)
        }
    }

    onWorkspacesChanged: syncModel()
    onAppIconMapChanged: { root._metaTick++; syncModel() }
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

    readonly property real titleBudget: {
        let baseUsed = root.sidePadL + root.sidePadR
        for (let i = 0; i < wsModel.count; i++) {
            const row = wsModel.get(i)
            const hasIcon = root.wsStyle !== "number" && row.winIcon.length > 0
            const wBase = (root.wsStyle === "numberIcon" && hasIcon) ? 62
                : ((root.wsStyle === "halfIcon" && hasIcon) ? 52 : 42)
            baseUsed += wBase + wsRow.spacing
        }
        return Math.max(0, Math.min(root.titleMaxW, root.maxWidth - baseUsed))
    }

    // Tall horizontal-only clip container: clips strictly on right overflow if needed,
    // while giving generous room ABOVE (28px), BELOW (12px), and LEFT (6px) so
    // popping 3D cutout numbers, slants, and offset shadows NEVER get cut off!
    Item {
        id: clipBand
        x: 0
        y: -28
        width: root.maxWidth
        height: root.height + 40
        clip: (wsRow.width + root.sidePadL + root.sidePadR) > root.maxWidth

        Row {
            id: wsRow
            x: root.sidePadL
            y: 28
            height: root.height
            spacing: 10

            add: Transition {
                enabled: !Config.reducedMotion
                ParallelAnimation {
                    NumberAnimation { property: "scale"; from: 0.76; to: 1.0; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
                    NumberAnimation { property: "y"; from: -7; to: 0; duration: 180; easing.type: Easing.OutCubic }
                }
            }
            move: Transition {
                enabled: !Config.reducedMotion
                NumberAnimation { properties: "x"; duration: 190; easing.type: Easing.OutCubic }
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
                        ? Math.max(66, wsNum.implicitWidth + 46)
                        : (useHalfIcon ? Math.max(60, wsNum.implicitWidth + 38) : Math.max(42, Math.min(96, wsNum.implicitWidth + 24)))

                    // Single shared lift/pop animation so number AND icon move upward locked together!
                    readonly property real emblemScale: wsWrap.elevated ? 1.12 : 1.0
                    readonly property real emblemLiftY: wsWrap.elevated ? -7 : 0
                    property real animLiftY: wsWrap.emblemLiftY
                    property real animScale: wsWrap.emblemScale
                    Behavior on animLiftY { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.34 } }
                    Behavior on animScale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.32 } }

                    opacity: 1.0
                    width: baseW + titleW
                    height: 46

                    Behavior on width {
                        enabled: !Config.reducedMotion
                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                    }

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

                        // Active window title smoothly revealed when chip grows
                        Text {
                            id: titleTxt
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: wsWrap.useHalfIcon ? (wsWrap.baseW + 6) : (wsWrap.baseW - 2)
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

                    // Full icon mode (pops cleanly above chip on active/hover!)
                    IconImage {
                        visible: wsWrap.useIconOnly
                        z: 2
                        x: wsWrap.expandingTitle ? 12 : ((wsWrap.baseW - width) / 2 - wsBar.lift)
                        y: wsBar.y + 4 + wsWrap.animLiftY
                        scale: wsWrap.animScale
                        transformOrigin: Item.Bottom
                        source: wsWrap.winIcon
                        implicitSize: 22
                    }

                    // HALF-ICON mode: true ~60% right half of the icon, sliced on its LEFT edge
                    // right against the 3D cutout number so it looks like the number carved right
                    // through it — AND lifts/scales upward locked together with the number!
                    Item {
                        id: halfIconSlice
                        visible: wsWrap.useHalfIcon
                        z: 2
                        readonly property real iconSz: 28
                        x: wsNum.x + wsNum.implicitWidth * 0.56
                        y: wsBar.y - iconSz * 0.30 + wsWrap.animLiftY
                        width: Math.round(iconSz * 0.68)
                        height: iconSz
                        clip: true
                        scale: wsWrap.animScale
                        transformOrigin: Item.BottomLeft
                        opacity: wsWrap.elevated ? 1.0 : 0.88
                        Behavior on opacity { NumberAnimation { duration: 140 } }

                        IconImage {
                            x: -Math.round(halfIconSlice.iconSz * 0.32)
                            y: 0
                            source: wsWrap.winIcon
                            implicitSize: halfIconSlice.iconSz
                        }
                    }

                    // Full icon beside number (numberIcon / BOTH mode) — lifts with the number!
                    IconImage {
                        visible: wsWrap.useNumIcon
                        z: 2
                        x: wsWrap.baseW - 30 - (wsWrap.elevated ? wsBar.lift : 0)
                        y: wsBar.y + 3 + wsWrap.animLiftY
                        scale: wsWrap.animScale
                        transformOrigin: Item.Bottom
                        source: wsWrap.winIcon
                        implicitSize: 19
                    }

                    // Popping 3D cutout workspace number (z: 3 so it sits crisply OVER the sliced half-icon!)
                    CutoutText {
                        id: wsNum
                        visible: !wsWrap.useIconOnly
                        z: 3
                        x: (wsWrap.useHalfIcon || wsWrap.useNumIcon || wsWrap.expandingTitle)
                            ? (11 - wsBar.lift)
                            : ((wsWrap.baseW - implicitWidth) / 2 - wsBar.lift)
                        y: (wsBar.y - implicitHeight * 0.40) + wsWrap.animLiftY
                        scale: wsWrap.animScale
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
}
