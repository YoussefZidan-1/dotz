import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services
import "depth"

// 3-layer Multi-Widget Depth Effect desktop wallpaper with KDE Plasma 6–inspired
// Edit Mode UX styled authentically in Sonic Mania:
//   - Desktop gently zooms out to 84% inside a gold-framed viewport on a deep navy canvas
//   - Top-center horizontal KDE-style toolbar (+ Add Widget, Style, Auto, Undo, Redo, Done, X)
//   - Left-side slide-in Widget Explorer drawer (desktop stays visible while adding!)
//   - Smart opposite-side Inspector drawer (context-aware Clock / CAVA / Music)
//   - Clean bottom-center status chip (active widget, W×H, clickable Lock/Unlock, hints)
//   - 8-handle unlimited window resizing, original-ratio lock, Delete X & magnetic snap guides
PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {
        item: win.isEditingThisScreen ? fullMask : emptyMask
        Region { item: (!Depth.editMode && win.activeWidgets.length > 0) ? hitSlot0 : emptyMask }
        Region { item: (!Depth.editMode && win.activeWidgets.length > 1) ? hitSlot1 : emptyMask }
        Region { item: (!Depth.editMode && win.activeWidgets.length > 2) ? hitSlot2 : emptyMask }
        Region { item: (!Depth.editMode && win.activeWidgets.length > 3) ? hitSlot3 : emptyMask }
        Region { item: (!Depth.editMode && win.activeWidgets.length > 4) ? hitSlot4 : emptyMask }
        Region { item: (!Depth.editMode && win.activeWidgets.length > 5) ? hitSlot5 : emptyMask }
    }
    WlrLayershell.layer: win.isEditingThisScreen ? WlrLayer.Overlay : WlrLayer.Background
    WlrLayershell.namespace: "dotz-depth-wallpaper"
    WlrLayershell.keyboardFocus: win.isEditingThisScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function encodeFilePath(p) {
        if (!p) return ""
        return "file://" + String(p).split("/").map(seg => encodeURIComponent(seg)).join("/")
    }

    readonly property string bgUrl: win.encodeFilePath(Depth.wallpaperPath)
    readonly property string fgUrl: win.encodeFilePath(Depth.fgPath)
    readonly property real dpr: (modelData && modelData.devicePixelRatio > 0) ? modelData.devicePixelRatio : 1.0
    readonly property int physW: Math.max(1, Math.round(win.width * win.dpr))
    readonly property int physH: Math.max(1, Math.round(win.height * win.dpr))
    readonly property bool isEditingThisScreen: Depth.editMode && (!Depth.editScreenName || Depth.editScreenName === (modelData ? modelData.name : ""))
    readonly property real uiScale: Math.max(0.65, Math.min(1.45, Math.min(win.width / 1920, win.height / 1080) * 1.15))
    readonly property var activeWidgets: {
        const _v = Depth.widgetsVersion
        return Depth.widgets.filter(w => !!w.enabled)
    }
    readonly property var activeCavaWidgets: {
        const _v = Depth.widgetsVersion
        return activeWidgets.filter(w => String(w.type || "").indexOf("cava_") === 0)
    }
    readonly property bool hasVisibleWidget: activeWidgets.length > 0
    readonly property var selWidget: {
        const _v = Depth.widgetsVersion
        return Depth.selectedWidget()
    }
    readonly property var firstMusicWidget: {
        const _v = Depth.widgetsVersion
        const arr = win.activeWidgets
        for (let i = 0; i < arr.length; i++) {
            const t = String(arr[i].type || "")
            if (t.indexOf("music_") === 0 && !arr[i].hideWhenStopped) return arr[i]
            if (t.indexOf("music_") === 0 && Media.hasPlayer) return arr[i]
        }
        return null
    }
    readonly property bool cavaNeeded: Depth.needsCava
    onCavaNeededChanged: Cava.depthActive = cavaNeeded
    Component.onCompleted: Cava.depthActive = cavaNeeded
    Component.onDestruction: Cava.depthActive = false

    property int tapCount: 0
    property string draggingId: ""
    property real dragStartMouseX: 0
    property real dragStartMouseY: 0
    property real dragStartFracX: 0.5
    property real dragStartFracY: 0.23
    property bool snappedX: false
    property bool snappedY: false

    // Window-style 8-handle resize state (NO upper size limit!)
    property string resizingId: ""
    property string resizeEdge: ""   // "l","r","t","b","tl","tr","bl","br"
    property real rsStartMX: 0
    property real rsStartMY: 0
    property real rsStartW: 260
    property real rsStartH: 120
    property real rsStartCX: 0
    property real rsStartCY: 0
    property real rsAspect: 2.0

    property var widgetSizes: ({})  // widgetId -> { w, h } natural unscaled sizes
    property int sizesVersion: 0

    // Smooth KDE Plasma 6 zoom-out preview transition!
    property real editFade: win.isEditingThisScreen ? 1.0 : 0.0
    property real stageScale: win.isEditingThisScreen ? 0.84 : 1.0
    property real stageShiftY: win.isEditingThisScreen ? 12 : 0
    property real topBarY: win.isEditingThisScreen ? 14 : -72
    property real botBarY: win.isEditingThisScreen ? 0 : 64
    Behavior on editFade { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    Behavior on stageScale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    Behavior on stageShiftY { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    Behavior on topBarY { SpringAnimation { spring: 6.2; damping: 0.38; mass: 0.72 } }
    Behavior on botBarY { SpringAnimation { spring: 6.0; damping: 0.38; mass: 0.74 } }

    Timer {
        id: tapResetTimer
        interval: 550
        onTriggered: win.tapCount = 0
    }

    function registerTap(id) {
        if (Depth.editMode) return
        win.tapCount++
        tapResetTimer.restart()
        if (win.tapCount >= 3) {
            win.tapCount = 0
            tapResetTimer.stop()
            if (id) Depth.selectedWidgetId = id
            Depth.editScreenName = win.modelData ? win.modelData.name : ""
            Depth.enterEditMode()
            editRoot.forceActiveFocus()
        }
    }

    function recordWidgetSize(id, w, h) {
        if (!id || w <= 0 || h <= 0) return
        const prev = win.widgetSizes[id]
        if (prev && Math.abs(prev.w - w) < 2 && Math.abs(prev.h - h) < 2) return
        win.widgetSizes[id] = { w: w, h: h }
        win.sizesVersion++
        const obj = Depth.widgetById(id)
        if (obj && String(obj.type || "").indexOf("cava_") !== 0) {
            Depth.recordOriginalAspect(id, w / Math.max(1, h))
        }
    }

    function visualSizeFor(w) {
        const _sv = win.sizesVersion
        const sz = win.widgetSizes[w.id]
        const isCava = String(w.type || "").indexOf("cava_") === 0
        const natW = sz ? sz.w : 260
        const natH = sz ? sz.h : 120
        const cw = Number(w.customWidth) > 0 ? Number(w.customWidth) : 0
        const ch = Number(w.customHeight) > 0 ? Number(w.customHeight) : 0
        const sc = Number(w.scale) || 1.0
        const bw = cw > 0 ? cw : (isCava ? natW : natW * sc)
        const bh = ch > 0 ? ch : (isCava ? natH : natH * sc)
        return { w: Math.max(24, bw), h: Math.max(24, bh) }
    }

    function boxForWidget(w) {
        const vs = win.visualSizeFor(w)
        const bw = vs.w + 16
        const bh = vs.h + 16
        return {
            x: Math.round(win.width * (Number(w.x) || 0.5) - bw / 2),
            y: Math.round(win.height * (Number(w.y) || 0.23) - bh / 2),
            w: Math.round(bw),
            h: Math.round(bh)
        }
    }

    function beginResize(w, edge, mx, my) {
        if (!w || win.width <= 0 || win.height <= 0) return
        const vs = win.visualSizeFor(w)
        Depth.selectedWidgetId = w.id
        win.resizingId = w.id
        win.resizeEdge = edge
        win.rsStartMX = mx
        win.rsStartMY = my
        win.rsStartW = vs.w
        win.rsStartH = vs.h
        win.rsStartCX = win.width * (Number(w.x) || 0.5)
        win.rsStartCY = win.height * (Number(w.y) || 0.23)
        // Always lock to the widget's TRUE original aspect ratio!
        win.rsAspect = Depth.originalAspectFor(w)
    }

    function applyResize(w, mx, my) {
        if (!w || win.resizingId !== w.id || win.width <= 0 || win.height <= 0) return
        const dx = mx - win.rsStartMX
        const dy = my - win.rsStartMY
        const e = win.resizeEdge
        const hasL = e.indexOf("l") !== -1
        const hasR = e.indexOf("r") !== -1
        const hasT = e.indexOf("t") !== -1
        const hasB = e.indexOf("b") !== -1

        // Minimum 24px so geometry cannot invert; NO maximum resize limit!
        let newW = win.rsStartW
        let newH = win.rsStartH
        if (hasR) newW = Math.max(24, win.rsStartW + dx)
        if (hasL) newW = Math.max(24, win.rsStartW - dx)
        if (hasB) newH = Math.max(24, win.rsStartH + dy)
        if (hasT) newH = Math.max(24, win.rsStartH - dy)

        if (w.lockAspect !== false) {
            if ((hasL || hasR) && (hasT || hasB)) {
                const sw = newW / Math.max(1, win.rsStartW)
                const sh = newH / Math.max(1, win.rsStartH)
                const pick = Math.abs(sw - 1) >= Math.abs(sh - 1) ? sw : sh
                newW = Math.max(24, win.rsStartW * pick)
                newH = Math.max(24, newW / win.rsAspect)
            } else if (hasL || hasR) {
                newH = Math.max(24, newW / win.rsAspect)
            } else if (hasT || hasB) {
                newW = Math.max(24, newH * win.rsAspect)
            }
        }

        const startLeft = win.rsStartCX - win.rsStartW / 2
        const startRight = win.rsStartCX + win.rsStartW / 2
        const startTop = win.rsStartCY - win.rsStartH / 2
        const startBottom = win.rsStartCY + win.rsStartH / 2

        let newCX = win.rsStartCX
        let newCY = win.rsStartCY
        if (hasL) newCX = startRight - newW / 2
        else if (hasR) newCX = startLeft + newW / 2
        if (hasT) newCY = startBottom - newH / 2
        else if (hasB) newCY = startTop + newH / 2

        Depth.updateWidget(w.id, {
            x: newCX / win.width,
            y: newCY / win.height,
            customWidth: Math.round(newW),
            customHeight: Math.round(newH)
        })
    }

    Item { id: fullMask; anchors.fill: parent }
    Item { id: emptyMask; x: 0; y: 0; width: 0; height: 0 }

    // Per-widget hit slots outside Edit Mode (supports up to 6 independent widgets + music controls,
    // strictly click-through everywhere else on the desktop!).
    function _hitBox(idx) {
        if (idx < 0 || idx >= win.activeWidgets.length) return { x: 0, y: 0, w: 0, h: 0 }
        return win.boxForWidget(win.activeWidgets[idx])
    }
    function _hitWidget(idx) {
        return (idx >= 0 && idx < win.activeWidgets.length) ? win.activeWidgets[idx] : null
    }
    function _isMusicWidget(w) {
        return !!w && String(w.type || "").indexOf("music_") === 0
    }
    Item {
        id: hitSlot0
        readonly property var ww: win._hitWidget(0)
        readonly property var bx: win._hitBox(0)
        x: bx.x; y: bx.y; width: bx.w; height: bx.h; z: win._isMusicWidget(ww) ? 5 : 100
        MouseArea { visible: !Depth.editMode && !!hitSlot0.ww && !win._isMusicWidget(hitSlot0.ww); anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.registerTap(hitSlot0.ww ? hitSlot0.ww.id : "") }
    }
    Item {
        id: hitSlot1
        readonly property var ww: win._hitWidget(1)
        readonly property var bx: win._hitBox(1)
        x: bx.x; y: bx.y; width: bx.w; height: bx.h; z: win._isMusicWidget(ww) ? 5 : 100
        MouseArea { visible: !Depth.editMode && !!hitSlot1.ww && !win._isMusicWidget(hitSlot1.ww); anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.registerTap(hitSlot1.ww ? hitSlot1.ww.id : "") }
    }
    Item {
        id: hitSlot2
        readonly property var ww: win._hitWidget(2)
        readonly property var bx: win._hitBox(2)
        x: bx.x; y: bx.y; width: bx.w; height: bx.h; z: win._isMusicWidget(ww) ? 5 : 100
        MouseArea { visible: !Depth.editMode && !!hitSlot2.ww && !win._isMusicWidget(hitSlot2.ww); anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.registerTap(hitSlot2.ww ? hitSlot2.ww.id : "") }
    }
    Item {
        id: hitSlot3
        readonly property var ww: win._hitWidget(3)
        readonly property var bx: win._hitBox(3)
        x: bx.x; y: bx.y; width: bx.w; height: bx.h; z: win._isMusicWidget(ww) ? 5 : 100
        MouseArea { visible: !Depth.editMode && !!hitSlot3.ww && !win._isMusicWidget(hitSlot3.ww); anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.registerTap(hitSlot3.ww ? hitSlot3.ww.id : "") }
    }
    Item {
        id: hitSlot4
        readonly property var ww: win._hitWidget(4)
        readonly property var bx: win._hitBox(4)
        x: bx.x; y: bx.y; width: bx.w; height: bx.h; z: win._isMusicWidget(ww) ? 5 : 100
        MouseArea { visible: !Depth.editMode && !!hitSlot4.ww && !win._isMusicWidget(hitSlot4.ww); anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.registerTap(hitSlot4.ww ? hitSlot4.ww.id : "") }
    }
    Item {
        id: hitSlot5
        readonly property var ww: win._hitWidget(5)
        readonly property var bx: win._hitBox(5)
        x: bx.x; y: bx.y; width: bx.w; height: bx.h; z: win._isMusicWidget(ww) ? 5 : 100
        MouseArea { visible: !Depth.editMode && !!hitSlot5.ww && !win._isMusicWidget(hitSlot5.ww); anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.registerTap(hitSlot5.ww ? hitSlot5.ww.id : "") }
    }

    // Outer dark Plasma-style workspace canvas visible strictly during Edit Mode!
    // Uses zero-bitmap 1px Rectangle grid lines inside a lazy Loader (saves ~8 MB vs full-screen Canvas!).
    Rectangle {
        z: -10
        anchors.fill: parent
        visible: win.editFade > 0.01
        opacity: win.editFade
        color: Theme.surfaceDeep

        Loader {
            anchors.fill: parent
            active: Depth.editMode || win.editFade > 0.01
            sourceComponent: Component {
                Item {
                    anchors.fill: parent
                    opacity: 0.18
                    Repeater {
                        model: Math.ceil(width / 48)
                        Rectangle {
                            required property int index
                            x: index * 48; y: 0; width: 1; height: parent.height
                            color: Theme.blue
                        }
                    }
                    Repeater {
                        model: Math.ceil(height / 48)
                        Rectangle {
                            required property int index
                            x: 0; y: index * 48; width: parent.width; height: 1
                            color: Theme.blue
                        }
                    }
                }
            }
        }
    }

    // ================= ZOOMABLE DESKTOP STAGE (KDE PLASMA 6 PREVIEW) =================
    Item {
        id: desktopStage
        z: 0
        width: win.width
        height: win.height
        x: 0
        y: win.stageShiftY
        transform: Scale {
            origin.x: desktopStage.width / 2
            origin.y: desktopStage.height / 2
            xScale: win.stageScale
            yScale: win.stageScale
        }

        // Bold crimson hard shadow offset behind the zoomed desktop preview card
        Rectangle {
            visible: win.editFade > 0.01
            opacity: win.editFade
            x: 12; y: 12
            width: parent.width; height: parent.height
            color: Theme.crimson
        }

        // Clipped 3-layer wallpaper viewport
        Item {
            anchors.fill: parent
            clip: Depth.editMode || win.editFade > 0.01

            // Layer 1: Background wallpaper
            Image {
                z: 0
                anchors.fill: parent
                source: win.bgUrl
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: win.physW
                sourceSize.height: win.physH
                asynchronous: true
                cache: false
                smooth: true
            }

            // Layer 2: Multi-Widget slot
            Item {
                id: widgetLayer
                z: 10
                anchors.fill: parent

                Repeater {
                    model: win.activeWidgets.length
                    DepthWidgetItem {
                        id: wItem
                        required property int index
                        readonly property var modelData: index < win.activeWidgets.length ? win.activeWidgets[index] : null
                        readonly property bool isCavaW: !!modelData && String(modelData.type || "").indexOf("cava_") === 0
                        readonly property string activeEditId: win.draggingId !== "" ? win.draggingId : win.resizingId
                        // Outside Edit Mode, live CAVA widgets render inside tight DepthCavaWindow surfaces
                        // so the full-screen 1080p background surface stays static (0 swaps/s)!
                        visible: !!modelData && (!isCavaW || Depth.editMode)
                        widget: modelData
                        uiScale: win.uiScale
                        opacity: (activeEditId !== "" && modelData && modelData.id !== activeEditId) ? 0.65 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        x: modelData ? Math.round(widgetLayer.width * (Number(modelData.x) || 0.5) - width / 2) : 0
                        y: modelData ? Math.round(widgetLayer.height * (Number(modelData.y) || 0.23) - height / 2) : 0

                        onNaturalWidthChanged: if (modelData) win.recordWidgetSize(modelData.id, naturalWidth, naturalHeight)
                        onNaturalHeightChanged: if (modelData) win.recordWidgetSize(modelData.id, naturalWidth, naturalHeight)
                        Component.onCompleted: if (modelData) win.recordWidgetSize(modelData.id, naturalWidth, naturalHeight)
                    }
                }
            }

            // Layer 3: Foreground cutout
            Image {
                z: 20
                anchors.fill: parent
                source: win.fgUrl
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: win.physW
                sourceSize.height: win.physH
                asynchronous: true
                cache: true
                smooth: true
                visible: status === Image.Ready
            }
        }

        // Crisp gold viewport frame when zoomed out in Edit Mode
        Rectangle {
            z: 25
            anchors.fill: parent
            color: "transparent"
            border.color: Theme.gold
            border.width: 4
            visible: win.editFade > 0.01
            opacity: win.editFade
        }

        // Edit Mode interactive overlay in exact unscaled 0..width / 0..height desktop coordinates!
        Item {
            id: editStage
            z: 30
            anchors.fill: parent
            visible: Depth.editMode || win.editFade > 0.01

            // Magnetic center & thirds alignment guides (ONLY while dragging!)
            Item {
                anchors.fill: parent
                visible: win.draggingId !== ""
                Rectangle { x: Math.round(parent.width / 3); y: 0; width: 1.5; height: parent.height; color: Qt.alpha(Theme.cyan, 0.35) }
                Rectangle { x: Math.round(parent.width * 2 / 3); y: 0; width: 1.5; height: parent.height; color: Qt.alpha(Theme.cyan, 0.35) }
                Rectangle { x: 0; y: Math.round(parent.height / 3); width: parent.width; height: 1.5; color: Qt.alpha(Theme.cyan, 0.35) }
                Rectangle { x: 0; y: Math.round(parent.height * 2 / 3); width: parent.width; height: 1.5; color: Qt.alpha(Theme.cyan, 0.35) }
                Rectangle {
                    x: Math.round(parent.width / 2) - (win.snappedX ? 1.5 : 0)
                    y: 0; width: win.snappedX ? 3 : 1.5; height: parent.height
                    color: win.snappedX ? Theme.gold : Qt.alpha(Theme.white, 0.55)
                }
                Rectangle {
                    x: 0; y: Math.round(parent.height / 2) - (win.snappedY ? 1.5 : 0)
                    width: parent.width; height: win.snappedY ? 3 : 1.5
                    color: win.snappedY ? Theme.gold : Qt.alpha(Theme.white, 0.55)
                }
            }

            // Click empty desktop to close open popups
            MouseArea {
                anchors.fill: parent
                enabled: Depth.editMode && !Depth.widgetMenuOpen && !Depth.inspectorOpen
                onClicked: Depth.widgetMenuOpen = false
            }

            // Calm empty-state card when no widgets are active
            Slant {
                visible: Depth.editMode && win.activeWidgets.length === 0 && !Depth.widgetMenuOpen
                anchors.centerIn: parent
                width: 400; height: 124
                slant: 12
                fill: Qt.alpha(Theme.surfaceDark, 0.94)
                borderColor: Theme.gold; borderWidth: 3
                shadowVisible: true; shadowColor: Theme.crimson; shadowX: 6; shadowY: 6
                Column {
                    anchors.centerIn: parent
                    spacing: 12
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "NO WIDGETS ON DESKTOP"
                        color: Theme.gold
                        font.family: Theme.displayFamily
                        font.pixelSize: 18
                    }
                    ManiaButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "ADD WIDGET"
                        iconKind: "star"
                        accent: true
                        fontSize: 12; barHeight: 30; popRoom: 6; minWidth: 168; slant: 6; shadowSize: 2
                        onClicked: Depth.widgetMenuOpen = true
                    }
                }
            }

            // Interactive draggable + 8-HANDLE RESIZABLE frames with KDE-style compact floating action handle!
            Repeater {
                model: Depth.editMode ? win.activeWidgets.length : 0
                Item {
                    id: frameWrap
                    required property int index
                    readonly property var modelData: index < win.activeWidgets.length ? win.activeWidgets[index] : null
                    readonly property bool isSel: !!modelData && Depth.selectedWidgetId === modelData.id
                    readonly property bool locked: !modelData || modelData.lockAspect !== false
                    readonly property bool isResizing: !!modelData && win.resizingId === modelData.id
                    readonly property bool isDragging: !!modelData && win.draggingId === modelData.id
                    readonly property color frameCol: isSel ? (locked ? Theme.gold : Theme.green) : Theme.cyan
                    readonly property var bx: modelData ? win.boxForWidget(modelData) : ({ x: 0, y: 0, w: 0, h: 0 })
                    readonly property bool flipBarBelow: bx.y < 76
                    readonly property bool isHovered: bodyDrag.containsMouse || frameHover.hovered || barHover.hovered
                    readonly property string activeEditId: win.draggingId !== "" ? win.draggingId : win.resizingId
                    visible: !!modelData
                    z: isSel ? 18 : (isHovered ? 12 : 4)
                    x: bx.x; y: bx.y; width: bx.w; height: bx.h
                    opacity: (activeEditId !== "" && modelData && modelData.id !== activeEditId) ? 0.65 : 1.0
                    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                    HoverHandler { id: frameHover }

                    // Clean Plasma-style border frame
                    Rectangle {
                        anchors.fill: parent
                        color: frameWrap.isSel
                            ? Qt.alpha(frameWrap.frameCol, 0.08)
                            : (frameWrap.isHovered ? Qt.alpha(Theme.cyan, 0.06) : "transparent")
                        border.color: frameWrap.frameCol
                        border.width: frameWrap.isSel ? 3 : (frameWrap.isHovered ? 2.2 : 1.5)
                    }

                    // Interior drag-to-move with magnetic center snapping
                    MouseArea {
                        id: bodyDrag
                        anchors.fill: parent
                        anchors.margins: 8
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: frameWrap.isDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        onPressed: (m) => {
                            if (!frameWrap.modelData) return
                            const pt = mapToItem(editStage, m.x, m.y)
                            Depth.selectedWidgetId = frameWrap.modelData.id
                            win.draggingId = frameWrap.modelData.id
                            win.dragStartMouseX = pt.x
                            win.dragStartMouseY = pt.y
                            win.dragStartFracX = Number(frameWrap.modelData.x) || 0.5
                            win.dragStartFracY = Number(frameWrap.modelData.y) || 0.23
                            win.snappedX = false
                            win.snappedY = false
                        }
                        onPositionChanged: (m) => {
                            if (!frameWrap.modelData || win.draggingId !== frameWrap.modelData.id || win.width <= 0 || win.height <= 0) return
                            const pt = mapToItem(editStage, m.x, m.y)
                            let nx = win.dragStartFracX + (pt.x - win.dragStartMouseX) / win.width
                            let ny = win.dragStartFracY + (pt.y - win.dragStartMouseY) / win.height
                            const snapX = 12 / win.width
                            const snapY = 12 / win.height
                            win.snappedX = Math.abs(nx - 0.5) < snapX
                            win.snappedY = Math.abs(ny - 0.5) < snapY
                            if (win.snappedX) nx = 0.5
                            if (win.snappedY) ny = 0.5
                            Depth.updateWidget(frameWrap.modelData.id, { x: nx, y: ny })
                        }
                        onReleased: { win.draggingId = ""; win.snappedX = false; win.snappedY = false }
                        onCanceled: { win.draggingId = ""; win.snappedX = false; win.snappedY = false }
                    }

                    // 4 EDGE RESIZE HANDLES
                    Repeater {
                        model: [
                            { edge: "l", cur: Qt.SizeHorCursor },
                            { edge: "r", cur: Qt.SizeHorCursor },
                            { edge: "t", cur: Qt.SizeVerCursor },
                            { edge: "b", cur: Qt.SizeVerCursor }
                        ]
                        MouseArea {
                            required property var modelData
                            readonly property string ed: modelData.edge
                            x: ed === "r" ? parent.width - 7 : (ed === "l" ? -7 : 8)
                            y: ed === "b" ? parent.height - 7 : (ed === "t" ? -7 : 8)
                            width: (ed === "l" || ed === "r") ? 14 : Math.max(8, parent.width - 16)
                            height: (ed === "t" || ed === "b") ? 14 : Math.max(8, parent.height - 16)
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: modelData.cur
                            onPressed: (m) => {
                                if (!frameWrap.modelData) return
                                const pt = mapToItem(editStage, m.x, m.y)
                                win.beginResize(frameWrap.modelData, ed, pt.x, pt.y)
                            }
                            onPositionChanged: (m) => {
                                if (!frameWrap.modelData || win.resizingId !== frameWrap.modelData.id) return
                                const pt = mapToItem(editStage, m.x, m.y)
                                win.applyResize(frameWrap.modelData, pt.x, pt.y)
                            }
                            onReleased: win.resizingId = ""
                            onCanceled: win.resizingId = ""

                            Rectangle {
                                visible: parent.containsMouse || frameWrap.isSel
                                anchors.centerIn: parent
                                width: (parent.ed === "l" || parent.ed === "r") ? 6 : 30
                                height: (parent.ed === "t" || parent.ed === "b") ? 6 : 30
                                radius: 2
                                color: parent.containsMouse ? Theme.white : frameWrap.frameCol
                                border.color: Theme.ink; border.width: 1
                            }
                        }
                    }

                    // 4 CORNER RESIZE HANDLES
                    Repeater {
                        model: [
                            { edge: "tl", cur: Qt.SizeFDiagCursor },
                            { edge: "tr", cur: Qt.SizeBDiagCursor },
                            { edge: "bl", cur: Qt.SizeBDiagCursor },
                            { edge: "br", cur: Qt.SizeFDiagCursor }
                        ]
                        Rectangle {
                            required property var modelData
                            readonly property string ed: modelData.edge
                            z: 6
                            x: (ed === "tl" || ed === "bl") ? -8 : parent.width - 8
                            y: (ed === "tl" || ed === "tr") ? -8 : parent.height - 8
                            width: 16; height: 16
                            color: chM.containsMouse ? Theme.white : frameWrap.frameCol
                            border.color: Theme.ink; border.width: 2
                            scale: chM.containsMouse ? 1.22 : 1.0
                            Behavior on scale { SpringAnimation { spring: 6.5; damping: 0.34 } }

                            MouseArea {
                                id: chM
                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                preventStealing: true
                                cursorShape: parent.modelData.cur
                                onPressed: (m) => {
                                    if (!frameWrap.modelData) return
                                    const pt = mapToItem(editStage, m.x, m.y)
                                    win.beginResize(frameWrap.modelData, parent.ed, pt.x, pt.y)
                                }
                                onPositionChanged: (m) => {
                                    if (!frameWrap.modelData || win.resizingId !== frameWrap.modelData.id) return
                                    const pt = mapToItem(editStage, m.x, m.y)
                                    win.applyResize(frameWrap.modelData, pt.x, pt.y)
                                }
                                onReleased: win.resizingId = ""
                                onCanceled: win.resizingId = ""
                            }
                        }
                    }

                    // KDE-style sleek floating contextual action handle (Lock • Gear • Remove X!)
                    // Auto-flips below near the top edge so nothing ever clips!
                    Slant {
                        z: 20
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: frameWrap.flipBarBelow ? (parent.height + 12) : -(height + 12)
                        width: barRow.implicitWidth + 28
                        height: 36
                        slant: 8
                        fill: frameWrap.isSel ? Theme.ink : Qt.alpha(Theme.surfaceDark, 0.94)
                        borderColor: frameWrap.isSel ? frameWrap.frameCol : Qt.alpha(Theme.cyan, 0.85)
                        borderWidth: 2
                        shadowVisible: frameWrap.isSel
                        shadowColor: Theme.crimson
                        shadowX: 3; shadowY: 3
                        opacity: (frameWrap.isSel || frameWrap.isHovered) ? 1.0 : 0.82
                        Behavior on opacity { NumberAnimation { duration: 120 } }

                        HoverHandler { id: barHover }

                        Row {
                            id: barRow
                            anchors.centerIn: parent
                            spacing: 7

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: frameWrap.modelData ? frameWrap.modelData.name.toUpperCase() : ""
                                color: frameWrap.isSel ? Theme.gold : Theme.white
                                font.family: Theme.displayFamily
                                font.pixelSize: 12
                                font.letterSpacing: 0.6
                                textFormat: Text.PlainText
                            }

                            Rectangle {
                                visible: frameWrap.isSel || frameWrap.isResizing
                                anchors.verticalCenter: parent.verticalCenter
                                width: dimTxt.implicitWidth + 10
                                height: 20; radius: 2
                                color: Theme.surfaceDeep
                                border.color: frameWrap.locked ? Theme.gold : Theme.green
                                border.width: 1
                                Text {
                                    id: dimTxt
                                    anchors.centerIn: parent
                                    text: {
                                        if (!frameWrap.modelData) return ""
                                        const vs = win.visualSizeFor(frameWrap.modelData)
                                        return Math.round(vs.w) + "×" + Math.round(vs.h)
                                    }
                                    color: frameWrap.locked ? Theme.gold : Theme.green
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    textFormat: Text.PlainText
                                }
                            }

                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 18; color: Theme.gridLine }

                            // Lock / Unlock original proportions
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26; height: 24; radius: 3
                                color: lockM.containsMouse ? Theme.gold : (frameWrap.locked ? Qt.alpha(Theme.gold, 0.22) : Theme.green)
                                border.color: frameWrap.locked ? Theme.gold : Theme.ink; border.width: 1.5
                                PixelIcon {
                                    anchors.centerIn: parent
                                    kind: frameWrap.locked ? "lock" : "unlock"
                                    size: 15
                                    color: lockM.containsMouse ? Theme.ink : (frameWrap.locked ? Theme.gold : Theme.white)
                                    accentColor: lockM.containsMouse ? Theme.crimson : (frameWrap.locked ? Theme.goldDeep : Theme.greenDeep)
                                }
                                MouseArea {
                                    id: lockM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!frameWrap.modelData) return
                                        const vs = win.visualSizeFor(frameWrap.modelData)
                                        Depth.setWidgetLockAspect(frameWrap.modelData.id, !frameWrap.locked, vs.w)
                                    }
                                }
                            }

                            // Configure / Gear
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26; height: 24; radius: 3
                                color: knobM.containsMouse ? Theme.gold : Theme.blue
                                border.color: Theme.ink; border.width: 1.5
                                PixelIcon {
                                    anchors.centerIn: parent
                                    kind: "gear"
                                    size: 15
                                    color: knobM.containsMouse ? Theme.ink : Theme.white
                                    accentColor: knobM.containsMouse ? Theme.crimson : Theme.cyan
                                }
                                MouseArea {
                                    id: knobM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (frameWrap.modelData) Depth.openInspector(frameWrap.modelData.id)
                                }
                            }

                            // Remove X (always one click away on every widget!)
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26; height: 24; radius: 3
                                color: delM.containsMouse ? Theme.gold : Theme.red
                                border.color: Theme.ink; border.width: 1.5
                                Item {
                                    anchors.centerIn: parent
                                    width: 11; height: 11
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 13; height: 2.6; radius: 1
                                        rotation: 45
                                        color: delM.containsMouse ? Theme.ink : Theme.white
                                    }
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 13; height: 2.6; radius: 1
                                        rotation: -45
                                        color: delM.containsMouse ? Theme.ink : Theme.white
                                    }
                                }
                                MouseArea {
                                    id: delM; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (frameWrap.modelData) Depth.removeWidget(frameWrap.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= 1:1 UNSCALED KDE PLASMA EDIT MODE CHROME =================
    Item {
        id: editRoot
        z: 50
        anchors.fill: parent
        visible: Depth.editMode || win.editFade > 0.01
        focus: Depth.editMode

        Keys.onEscapePressed: {
            if (Depth.inspectorOpen) Depth.closeInspector()
            else if (Depth.widgetMenuOpen) Depth.widgetMenuOpen = false
            else Depth.cancelEdit()
        }
        Keys.onReturnPressed: {
            if (!Depth.inspectorOpen) Depth.applyEdit()
        }
        Keys.onPressed: (ev) => {
            const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0
            const shift = (ev.modifiers & Qt.ShiftModifier) !== 0
            if (ctrl && ev.key === Qt.Key_Z) {
                if (shift) Depth.redo()
                else Depth.undo()
                ev.accepted = true
            } else if (ctrl && ev.key === Qt.Key_Y) {
                Depth.redo()
                ev.accepted = true
            }
        }

        // ---- KDE PLASMA 6 STYLE TOP-CENTER FLOATING TOOLBAR ----
        Slant {
            id: kdeTopBar
            anchors.horizontalCenter: parent.horizontalCenter
            y: win.topBarY
            width: Math.min(parent.width - 28, topRow.implicitWidth + 46)
            height: 50
            slant: 12
            fill: Qt.alpha(Theme.ink, 0.96)
            borderColor: Theme.gold
            borderWidth: 2.5
            shadowVisible: true
            shadowColor: Theme.crimson
            shadowX: 5; shadowY: 5
            opacity: win.editFade

            Row {
                id: topRow
                anchors.centerIn: parent
                spacing: 8

                ManiaHeader {
                    visible: win.width > 1120
                    anchors.verticalCenter: parent.verticalCenter
                    text: "EDIT MODE"
                    fontSize: 15
                    ribbonHeight: 26
                    pointSize: 11
                    sidePadding: 14
                    minRibbonWidth: 118
                    maxRibbonWidth: 160
                }

                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "ADD WIDGET"
                    iconKind: "star"
                    accent: Depth.widgetMenuOpen
                    fontSize: 11; barHeight: 28; popRoom: 6; minWidth: 128; slant: 6; shadowSize: 2
                    onClicked: {
                        Depth.inspectorOpen = false
                        Depth.widgetMenuOpen = !Depth.widgetMenuOpen
                    }
                }

                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "STYLE"
                    iconKind: "gear"
                    accent: Depth.inspectorOpen
                    fontSize: 11; barHeight: 28; popRoom: 6; minWidth: 92; slant: 6; shadowSize: 2
                    onClicked: {
                        if (Depth.inspectorOpen) Depth.closeInspector()
                        else Depth.openInspector(Depth.selectedWidgetId)
                    }
                }

                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "AUTO"
                    iconKind: "ring"
                    fontSize: 11; barHeight: 28; popRoom: 6; minWidth: 84; slant: 6; shadowSize: 2
                    onClicked: Depth.autoPlaceSelected()
                }

                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 2; height: 24; color: Theme.gridLine }

                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "UNDO"
                    enabled: Depth.canUndo
                    quiet: true
                    fontSize: 10; barHeight: 26; popRoom: 6; minWidth: 66; slant: 6; shadowSize: 1
                    onClicked: Depth.undo()
                }

                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "REDO"
                    enabled: Depth.canRedo
                    quiet: true
                    fontSize: 10; barHeight: 26; popRoom: 6; minWidth: 66; slant: 6; shadowSize: 1
                    onClicked: Depth.redo()
                }

                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 2; height: 24; color: Theme.gridLine }

                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "RESET"
                    quiet: true
                    fontSize: 10; barHeight: 26; popRoom: 6; minWidth: 64; slant: 6; shadowSize: 1
                    onClicked: Depth.resetClock()
                }

                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "DONE"
                    accent: true
                    fontSize: 12; barHeight: 28; popRoom: 6; minWidth: 82; slant: 6; shadowSize: 2
                    onClicked: Depth.applyEdit()
                }

                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "X"
                    danger: true
                    fontSize: 11; barHeight: 28; popRoom: 6; minWidth: 36; slant: 6; shadowSize: 2
                    onClicked: Depth.cancelEdit()
                }
            }
        }

        // ---- LAZY LEFT-SIDE KDE WIDGET EXPLORER DRAWER (0 bytes when closed!) ----
        // Unsized Loader (or LazyLoader) so Qt NEVER forces width/height to 1920x1080!
        Loader {
            id: menuLoader
            active: Depth.editMode && Depth.widgetMenuOpen
            sourceComponent: Component {
                DepthWidgetMenu {
                    property bool userDragged: false
                    property real dragX: 0
                    property real dragY: 0
                    open: true
                    x: userDragged ? dragX : 16
                    y: userDragged ? dragY : 78
                    height: Math.min(editRoot.height - 134, 680)
                    onDraggedTo: (nx, ny) => {
                        userDragged = true
                        dragX = Math.max(10, Math.min(editRoot.width - width - 10, nx))
                        dragY = Math.max(70, Math.min(editRoot.height - height - 10, ny))
                    }
                }
            }
        }

        // ---- LAZY RIGHT-SIDE / SMART-FLIPPING INSPECTOR DRAWER (0 bytes when closed!) ----
        Loader {
            id: inspLoader
            active: Depth.editMode && Depth.inspectorOpen
            sourceComponent: Component {
                DepthWidgetInspector {
                    property bool userDragged: false
                    property real dragX: 0
                    property real dragY: 0
                    readonly property bool widgetOnRight: !!win.selWidget && (Number(win.selWidget.x) || 0.5) > 0.52
                    open: true
                    x: userDragged ? dragX : (widgetOnRight ? 16 : Math.max(16, editRoot.width - width - 16))
                    y: userDragged ? dragY : 78
                    height: Math.min(editRoot.height - 134, 720)
                    onDraggedTo: (nx, ny) => {
                        userDragged = true
                        dragX = Math.max(10, Math.min(editRoot.width - width - 10, nx))
                        dragY = Math.max(70, Math.min(editRoot.height - height - 10, ny))
                    }
                    Behavior on x { enabled: !userDragged; SpringAnimation { spring: 5.5; damping: 0.42 } }
                }
            }
        }

        // ---- CALM KDE-STYLE BOTTOM-CENTER STATUS CHIP ----
        Slant {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            width: Math.min(parent.width - 32, statusRow.implicitWidth + 36)
            height: 30
            slant: 8
            fill: Qt.alpha(Theme.ink, 0.90)
            borderColor: Theme.blue
            borderWidth: 1.5
            shadowVisible: false
            opacity: win.editFade
            transform: Translate { y: win.botBarY }

            Row {
                id: statusRow
                anchors.centerIn: parent
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.selWidget ? win.selWidget.name.toUpperCase() : "NO SELECTION"
                    color: Theme.gold
                    font.family: Theme.displayFamily
                    font.pixelSize: 10
                    textFormat: Text.PlainText
                }

                Text {
                    visible: !!win.selWidget
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        if (!win.selWidget) return ""
                        const vs = win.visualSizeFor(win.selWidget)
                        return Math.round(vs.w) + "×" + Math.round(vs.h) + " px"
                    }
                    color: Theme.white
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    font.bold: true
                    textFormat: Text.PlainText
                }

                PixelIcon {
                    visible: !!win.selWidget
                    anchors.verticalCenter: parent.verticalCenter
                    kind: (!win.selWidget || win.selWidget.lockAspect !== false) ? "lock" : "unlock"
                    size: 13
                    color: (!win.selWidget || win.selWidget.lockAspect !== false) ? Theme.gold : Theme.green
                    accentColor: (!win.selWidget || win.selWidget.lockAspect !== false) ? Theme.goldDeep : Theme.greenDeep
                }

                Text {
                    visible: win.width > 900
                    anchors.verticalCenter: parent.verticalCenter
                    text: "•   Drag to move   •   Borders resize   •   Ctrl+Z Undo   •   Enter Done   •   Esc Cancel"
                    color: Theme.textSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
