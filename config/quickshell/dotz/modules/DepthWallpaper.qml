import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services
import "depth"
import "../utils/widgetRegistry.js" as WidgetRegistry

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
        id: dynamicMask
        item: win.isEditingThisScreen ? fullMask : emptyMask
    }
    Component { id: hitRegionComp; Region {} }
    property var _hitRegions: []
    function _syncHitRegions() {
        const pool = win._hitRegions.slice()
        const wanted = []
        if (!Depth.editMode) {
            for (let j = 0; j < hitRepeater.count; j++) {
                const it = hitRepeater.itemAt(j)
                if (it) wanted.push(it)
            }
        }
        // Reuse existing Region objects in-place; grow/shrink only on count delta
        while (pool.length < wanted.length) {
            const r = hitRegionComp.createObject(dynamicMask)
            if (!r) break
            pool.push(r)
        }
        while (pool.length > wanted.length) {
            const dead = pool.pop()
            if (dead && dead.destroy) dead.destroy()
        }
        for (let k = 0; k < pool.length; k++) {
            if (pool[k].item !== wanted[k]) pool[k].item = wanted[k]
        }
        win._hitRegions = pool
        dynamicMask.regions = pool
    }
    Connections {
        target: Depth
        function onEditModeChanged() { Qt.callLater(win._syncHitRegions) }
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
    property var fgRect: null
    FileView {
        id: fgRectFile
        path: Depth.fgPath ? (Depth.fgPath + ".rect.json") : ""
        printErrors: false
        onLoaded: {
            if (!Depth.fgPath || fgRectFile.path !== (Depth.fgPath + ".rect.json")) {
                win.fgRect = null
                return
            }
            try {
                const r = JSON.parse(String(fgRectFile.text() || ""))
                if (r && r.w > 0 && r.h > 0) win.fgRect = r
                else win.fgRect = null
            } catch (e) { win.fgRect = null }
        }
        onLoadFailed: win.fgRect = null
    }
    onFgUrlChanged: win.fgRect = null
    readonly property real dpr: (modelData && modelData.devicePixelRatio > 0) ? modelData.devicePixelRatio : 1.0
    readonly property int physW: Math.max(1, Math.round(win.width * win.dpr))
    readonly property int physH: Math.max(1, Math.round(win.height * win.dpr))
    readonly property bool isEditingThisScreen: Depth.editMode && (!Depth.editScreenName || Depth.editScreenName === (modelData ? modelData.name : ""))
    readonly property real uiScale: Math.max(0.65, Math.min(1.45, Math.min(win.width / 1920, win.height / 1080) * 1.15))
    // Stable ID list so Repeater NEVER destroys & reloads widgets during drag, resize,
    // Inspector edits, or undo/redo — only when the set of enabled widget IDs changes!
    property var activeWidgetIds: []
    property string _activeIdsKey: ""
    function _syncActiveWidgetIds() {
        const ids = []
        const arr = Depth.widgets || []
        for (let i = 0; i < arr.length; i++) {
            if (arr[i] && arr[i].enabled) ids.push(String(arr[i].id))
        }
        const key = ids.join("\x1f")
        if (key !== win._activeIdsKey) {
            win._activeIdsKey = key
            win.activeWidgetIds = ids
        }
    }
    readonly property var activeWidgets: {
        const _v = Depth.widgetsVersion
        return Depth.widgets.filter(w => !!w.enabled)
    }
    readonly property var selWidget: {
        const _v = Depth.widgetsVersion
        return Depth.selectedWidget()
    }
    Component.onCompleted: win._syncActiveWidgetIds()
    Connections {
        target: Depth
        function onWidgetsVersionChanged() {
            win._syncActiveWidgetIds()
            const alive = ({})
            for (let i = 0; i < Depth.widgets.length; i++) alive[Depth.widgets[i].id] = true
            let pruned = false
            for (const k in win.widgetSizes) {
                if (!alive[k]) {
                    delete win.widgetSizes[k]
                    pruned = true
                }
            }
            if (pruned) win.sizesVersion++
        }
    }

    property int tapCount: 0
    property string draggingId: ""
    property real dragStartMouseX: 0
    property real dragStartMouseY: 0
    property real dragStartFracX: 0.5
    property real dragStartFracY: 0.23
    property real dragCurFracX: 0.5
    property real dragCurFracY: 0.23
    property bool snappedX: false
    property bool snappedY: false

    // Window-style 8-handle resize state (local preview until release -> 60 FPS!)
    property string resizingId: ""
    property string resizeEdge: ""   // "l","r","t","b","tl","tr","bl","br"
    property real rsStartMX: 0
    property real rsStartMY: 0
    property real rsStartW: 260
    property real rsStartH: 120
    property real rsStartCX: 0
    property real rsStartCY: 0
    property real rsCurW: 260
    property real rsCurH: 120
    property real rsCurCX: 0
    property real rsCurCY: 0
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
        if (w && win.resizingId === w.id) {
            return { w: Math.max(24, win.rsCurW), h: Math.max(24, win.rsCurH) }
        }
        const sz = win.widgetSizes[w.id]
        const direct = WidgetRegistry.hasCapability(w.type, "directResize")
        const defSz = WidgetRegistry.defaultSizeFor(w.type)
        const natW = sz ? sz.w : defSz.width
        const natH = sz ? sz.h : defSz.height
        const cw = Number(w.customWidth) > 0 ? Number(w.customWidth) : 0
        const ch = Number(w.customHeight) > 0 ? Number(w.customHeight) : 0
        const sc = Number(w.scale) || 1.0
        const bw = cw > 0 ? cw : (direct ? natW : natW * sc)
        const bh = ch > 0 ? ch : (direct ? natH : natH * sc)
        return { w: Math.max(24, bw), h: Math.max(24, bh) }
    }

    function effectiveCenterFor(w) {
        if (!w) return { x: win.width * 0.5, y: win.height * 0.23 }
        if (win.draggingId === w.id) {
            return { x: win.width * win.dragCurFracX, y: win.height * win.dragCurFracY }
        }
        if (win.resizingId === w.id) {
            return { x: win.rsCurCX, y: win.rsCurCY }
        }
        return { x: win.width * (Number(w.x) || 0.5), y: win.height * (Number(w.y) || 0.23) }
    }

    function boxForWidget(w) {
        const vs = win.visualSizeFor(w)
        const c = win.effectiveCenterFor(w)
        const bw = vs.w + 16
        const bh = vs.h + 16
        return {
            x: Math.round(c.x - bw / 2),
            y: Math.round(c.y - bh / 2),
            w: Math.round(bw),
            h: Math.round(bh)
        }
    }

    function beginResize(w, edge, mx, my) {
        if (!w || win.width <= 0 || win.height <= 0) return
        const vs = win.visualSizeFor(w)
        Depth.selectedWidgetId = w.id
        win.rsStartMX = mx
        win.rsStartMY = my
        win.rsStartW = vs.w
        win.rsStartH = vs.h
        win.rsStartCX = win.width * (Number(w.x) || 0.5)
        win.rsStartCY = win.height * (Number(w.y) || 0.23)
        win.rsCurW = win.rsStartW
        win.rsCurH = win.rsStartH
        win.rsCurCX = win.rsStartCX
        win.rsCurCY = win.rsStartCY
        win.resizeEdge = edge
        // Always lock to the widget's TRUE original aspect ratio!
        win.rsAspect = Depth.originalAspectFor(w)
        win.resizingId = w.id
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

        // Update local preview only — committed once on release for locked 60 FPS!
        win.rsCurW = newW
        win.rsCurH = newH
        win.rsCurCX = newCX
        win.rsCurCY = newCY
    }

    function commitResize(w) {
        if (!w || win.resizingId !== w.id || win.width <= 0 || win.height <= 0) {
            win.resizingId = ""
            return
        }
        const id = w.id
        const nx = win.rsCurCX / win.width
        const ny = win.rsCurCY / win.height
        const nw = Math.round(win.rsCurW)
        const nh = Math.round(win.rsCurH)
        win.resizingId = ""
        Depth.updateWidget(id, { x: nx, y: ny, customWidth: nw, customHeight: nh })
    }

    function commitDrag(id) {
        if (!id || win.draggingId !== id) {
            win.draggingId = ""
            win.snappedX = false
            win.snappedY = false
            return
        }
        const nx = win.dragCurFracX
        const ny = win.dragCurFracY
        win.draggingId = ""
        win.snappedX = false
        win.snappedY = false
        if (Math.abs(nx - win.dragStartFracX) > 0.0001 || Math.abs(ny - win.dragStartFracY) > 0.0001) {
            Depth.updateWidget(id, { x: nx, y: ny })
        }
    }

    Item { id: fullMask; anchors.fill: parent }
    Item { id: emptyMask; x: 0; y: 0; width: 0; height: 0 }

    // Dynamic per-widget hit slots outside Edit Mode — z-order & interactivity driven strictly by WidgetRegistry!
    Repeater {
        id: hitRepeater
        model: win.activeWidgetIds
        onCountChanged: Qt.callLater(win._syncHitRegions)
        onItemAdded: Qt.callLater(win._syncHitRegions)
        onItemRemoved: Qt.callLater(win._syncHitRegions)
        delegate: Item {
            id: hitSlot
            required property string modelData
            readonly property var widgetObj: {
                const _v = Depth.widgetsVersion
                return Depth.widgetById(hitSlot.modelData)
            }
            readonly property var bx: widgetObj ? win.boxForWidget(widgetObj) : ({ x: 0, y: 0, w: 0, h: 0 })
            readonly property bool isInteractive: WidgetRegistry.hasCapability(widgetObj ? widgetObj.type : "", "interactive")
            x: bx.x; y: bx.y; width: bx.w; height: bx.h
            z: WidgetRegistry.hitZFor(widgetObj ? widgetObj.type : "")
            MouseArea {
                visible: !Depth.editMode && !hitSlot.isInteractive
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: win.registerTap(hitSlot.modelData)
            }
        }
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
                    model: win.activeWidgetIds
                    DepthWidgetItem {
                        id: wItem
                        required property string modelData
                        readonly property var widgetObj: {
                            const _v = Depth.widgetsVersion
                            return Depth.widgetById(wItem.modelData)
                        }
                        readonly property var effCenter: win.effectiveCenterFor(widgetObj)
                        readonly property string activeEditId: win.draggingId !== "" ? win.draggingId : win.resizingId
                        visible: !!widgetObj
                        widget: widgetObj
                        uiScale: win.uiScale
                        opacity: (activeEditId !== "" && wItem.modelData !== activeEditId) ? 0.65 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        x: Math.round(effCenter.x - width / 2)
                        y: Math.round(effCenter.y - height / 2)
                        transform: Scale {
                            origin.x: wItem.width / 2
                            origin.y: wItem.height / 2
                            xScale: (win.resizingId === wItem.modelData && win.rsStartW > 0) ? (win.rsCurW / win.rsStartW) : 1.0
                            yScale: (win.resizingId === wItem.modelData && win.rsStartH > 0) ? (win.rsCurH / win.rsStartH) : 1.0
                        }

                        onNaturalWidthChanged: if (widgetObj && win.draggingId !== modelData && win.resizingId !== modelData) win.recordWidgetSize(modelData, naturalWidth, naturalHeight)
                        onNaturalHeightChanged: if (widgetObj && win.draggingId !== modelData && win.resizingId !== modelData) win.recordWidgetSize(modelData, naturalWidth, naturalHeight)
                        Component.onCompleted: if (widgetObj) win.recordWidgetSize(modelData, naturalWidth, naturalHeight)
                    }
                }
            }

            // Layer 3: Foreground cutout (uses tight alpha bbox crop sidecar when available!)
            Image {
                z: 20
                readonly property var r: win.fgRect
                readonly property bool hasCrop: !!(r && r.srcW > 0 && r.srcH > 0)
                readonly property real coverScale: hasCrop ? Math.max(parent.width / r.srcW, parent.height / r.srcH) : 1.0
                readonly property real drawW: hasCrop ? (r.srcW * coverScale) : parent.width
                readonly property real drawH: hasCrop ? (r.srcH * coverScale) : parent.height
                readonly property real offX: hasCrop ? ((parent.width - drawW) * 0.5) : 0
                readonly property real offY: hasCrop ? ((parent.height - drawH) * 0.5) : 0
                x: hasCrop ? Math.round(offX + r.x * drawW) : 0
                y: hasCrop ? Math.round(offY + r.y * drawH) : 0
                width: hasCrop ? Math.ceil(r.w * drawW) : parent.width
                height: hasCrop ? Math.ceil(r.h * drawH) : parent.height
                source: win.fgUrl
                fillMode: hasCrop ? Image.Stretch : Image.PreserveAspectCrop
                sourceSize.width: Math.max(1, Math.round(width * win.dpr))
                sourceSize.height: Math.max(1, Math.round(height * win.dpr))
                asynchronous: true
                cache: false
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
                model: Depth.editMode ? win.activeWidgetIds.length : 0
                Item {
                    id: frameWrap
                    required property int index
                    readonly property var modelData: {
                        const _v = Depth.widgetsVersion
                        return index < win.activeWidgetIds.length ? Depth.widgetById(win.activeWidgetIds[index]) : null
                    }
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
                            win.dragStartMouseX = pt.x
                            win.dragStartMouseY = pt.y
                            win.dragStartFracX = Number(frameWrap.modelData.x) || 0.5
                            win.dragStartFracY = Number(frameWrap.modelData.y) || 0.23
                            win.dragCurFracX = win.dragStartFracX
                            win.dragCurFracY = win.dragStartFracY
                            win.snappedX = false
                            win.snappedY = false
                            win.draggingId = frameWrap.modelData.id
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
                            win.dragCurFracX = nx
                            win.dragCurFracY = ny
                        }
                        onReleased: if (frameWrap.modelData) win.commitDrag(frameWrap.modelData.id)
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
                            onReleased: if (frameWrap.modelData) win.commitResize(frameWrap.modelData)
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
                                onReleased: if (frameWrap.modelData) win.commitResize(frameWrap.modelData)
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
        DepthEditToolbar {
            id: kdeTopBar
            y: win.topBarY
            hostWidth: parent.width
            opacity: win.editFade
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
