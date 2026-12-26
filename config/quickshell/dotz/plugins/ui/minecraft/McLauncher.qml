import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import "../../../utils/math.js" as MathUtil
import "components"

// Authentic Minecraft Creative Inventory Launcher with 3 native tabs:
//   - APPS : 9-column indented #8B8B8B item slots with real DesktopEntries icons
//   - CLIP : Persistent clipboard history (SUPER+V / `clip `) with vault safety
//   - CALC : Live safe recursive-descent calculator (SUPER+= / `=`)
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-launcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property string mode: "apps"   // "apps" | "clip" | "calc"
    property string query: ""
    property int selIdx: 0
    property bool showTip: PluginManager.getSetting("minecraft", "showTooltips", true)
    property var calcHistory: []

    readonly property var apps: {
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : []
        const q = win.query.trim().toLowerCase()
        const out = []
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            if (!a || a.noDisplay) continue
            const nm = String(a.name || "")
            if (!q || nm.toLowerCase().indexOf(q) !== -1) out.push(a)
        }
        out.sort((a, b) => String(a.name || "").localeCompare(String(b.name || "")))
        return out
    }

    readonly property var clipEntries: {
        // Bind to Clipboard.unlockVersion and Clipboard.model.count so QML recomputes live
        const _v = Clipboard.unlockVersion
        const _c = Clipboard.model.count
        void _v
        void _c
        const q = win.query.trim().toLowerCase()
        const out = []
        for (let i = 0; i < Clipboard.model.count; i++) {
            const r = Clipboard.model.get(i)
            const locked = !!r.locked && !Clipboard.isUnlocked(r.id)
            const txt = r.locked ? (Clipboard.isUnlocked(r.id) ? Clipboard.unlockedText(r.id) : "") : String(r.text || "")
            const display = locked ? "[LOCKED VAULT ITEM]" : txt.replace(/\s+/g, " ").trim()
            if (q && (locked || display.toLowerCase().indexOf(q) === -1)) continue
            out.push({
                id: r.id,
                rawText: txt,
                display: display,
                stamp: String(r.stamp || ""),
                favorite: !!r.favorite,
                locked: locked,
                isUrl: !!r.isUrl,
                domain: String(r.domain || "")
            })
        }
        return out
    }

    readonly property string calcResult: {
        const raw = win.query.trim()
        if (!raw) return ""
        const expr = raw.startsWith("=") ? raw.slice(1).trim() : raw
        if (!expr) return ""
        const ans = MathUtil.evalMath(expr)
        return ans === null ? "" : String(ans)
    }

    function applyPrefixMode() {
        const p = String(ShellState.launcherPrefix || "")
        if (p.indexOf("clip") === 0) {
            win.mode = "clip"
            win.query = ""
            searchInput.text = ""
        } else if (p.indexOf("=") === 0) {
            win.mode = "calc"
            win.query = ""
            searchInput.text = ""
        } else {
            win.mode = "apps"
        }
        win.selIdx = 0
    }

    function switchMode(m) {
        win.mode = m
        win.selIdx = 0
        searchInput.forceActiveFocus()
    }

    function launchAt(idx) {
        if (idx < 0 || idx >= win.apps.length) return
        const app = win.apps[idx]
        if (app && app.execute) app.execute()
        ShellState.closePanel()
    }

    function copyClipAt(idx) {
        if (idx < 0 || idx >= win.clipEntries.length) return
        const it = win.clipEntries[idx]
        if (!it || it.locked) return
        Clipboard.copyText(it.rawText, "CLIPBOARD", false)
        ShellState.closePanel()
    }

    function acceptCalc() {
        if (!win.calcResult) return
        const expr = win.query.trim().replace(/^=\s*/, "")
        Clipboard.copyText(win.calcResult, "CALC", false)
        const next = [{ expr: expr, ans: win.calcResult }].concat(win.calcHistory).slice(0, 8)
        win.calcHistory = next
        ShellState.closePanel()
    }

    function activeCount() {
        if (win.mode === "apps") return win.apps.length
        if (win.mode === "clip") return win.clipEntries.length
        return 0
    }

    onQueryChanged: {
        selIdx = 0
        if (win.mode === "apps" && win.query.startsWith("=")) {
            win.mode = "calc"
            win.query = win.query.slice(1)
            searchInput.text = win.query
        }
    }

    Connections {
        target: ShellState
        function onLauncherPrefixChanged() { win.applyPrefixMode() }
    }

    Component.onCompleted: {
        win.applyPrefixMode()
        searchInput.forceActiveFocus()
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.56
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    McPanel {
        id: invPanel
        width: 556
        height: 468
        anchors.centerIn: parent
        pad: 12

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            spacing: 10

            // Header + classic black search input
            Item {
                width: parent.width; height: 28
                Text {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: win.mode === "clip" ? "Chest: Clipboard" : (win.mode === "calc" ? "Crafting: Calc" : "Creative Inventory")
                    color: "#3F3F3F"; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                }
                Rectangle {
                    width: 248; height: 26
                    anchors.right: closeBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    color: "#000000"; border.color: "#A0A0A0"; border.width: 2
                    TextInput {
                        id: searchInput
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 12
                        onTextChanged: win.query = text
                        Keys.onPressed: (ev) => {
                            if (ev.key === Qt.Key_Escape) { ShellState.closePanel(); ev.accepted = true }
                            else if (ev.key === Qt.Key_Tab) {
                                win.switchMode(win.mode === "apps" ? "clip" : (win.mode === "clip" ? "calc" : "apps"))
                                ev.accepted = true
                            }
                            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                                if (win.mode === "apps") {
                                    if (win.calcResult.length > 0 && win.apps.length === 0) win.acceptCalc()
                                    else win.launchAt(win.selIdx)
                                } else if (win.mode === "clip") win.copyClipAt(win.selIdx)
                                else win.acceptCalc()
                                ev.accepted = true
                            }
                            else if (win.mode === "apps") {
                                const cols = 9
                                if (ev.key === Qt.Key_Right && win.selIdx + 1 < win.apps.length) { win.selIdx++; appGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                                else if (ev.key === Qt.Key_Left && win.selIdx > 0) { win.selIdx--; appGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                                else if (ev.key === Qt.Key_Down && win.selIdx + cols < win.apps.length) { win.selIdx += cols; appGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                                else if (ev.key === Qt.Key_Up && win.selIdx - cols >= 0) { win.selIdx -= cols; appGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                            }
                            else if (win.mode === "clip") {
                                if (ev.key === Qt.Key_Down && win.selIdx + 1 < win.clipEntries.length) { win.selIdx++; clipList.positionViewAtIndex(win.selIdx, ListView.Contain); ev.accepted = true }
                                else if (ev.key === Qt.Key_Up && win.selIdx > 0) { win.selIdx--; clipList.positionViewAtIndex(win.selIdx, ListView.Contain); ev.accepted = true }
                            }
                        }
                        Text {
                            visible: searchInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.mode === "clip" ? "Filter clipboard..." : (win.mode === "calc" ? "e.g. 15% of 240 or sqrt(144)" : "Search items... (or =math)")
                            color: "#777777"; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        }
                    }
                }
                McButton {
                    id: closeBtn
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: "×"; minWidth: 26; barHeight: 24; fontSize: 12
                    onClicked: ShellState.closePanel()
                }
            }

            // Creative Inventory style tab strip
            Row {
                width: parent.width; height: 26; spacing: 6
                McButton { text: "Apps (" + win.apps.length + ")"; minWidth: 100; barHeight: 24; fontSize: 10; darkMode: win.mode === "apps"; onClicked: win.switchMode("apps") }
                McButton { text: "Clipboard (" + win.clipEntries.length + ")"; minWidth: 118; barHeight: 24; fontSize: 10; darkMode: win.mode === "clip"; onClicked: win.switchMode("clip") }
                McButton { text: "Calculator"; minWidth: 96; barHeight: 24; fontSize: 10; darkMode: win.mode === "calc"; onClicked: win.switchMode("calc") }
                Item { width: 1; height: 1 }
                Rectangle {
                    visible: win.mode === "apps" && win.calcResult.length > 0
                    width: quickAns.implicitWidth + 14; height: 24
                    color: "#212121"; border.color: "#80FF20"; border.width: 2
                    Text {
                        id: quickAns; anchors.centerIn: parent
                        text: "= " + win.calcResult
                        color: "#80FF20"; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.acceptCalc() }
                }
                McButton {
                    visible: win.mode === "clip"
                    text: "Clear"; minWidth: 58; barHeight: 24; fontSize: 10
                    onClicked: Clipboard.clearAll()
                }
            }

            // MODE 1: 9-column indented app slot grid!
            GridView {
                id: appGrid
                visible: win.mode === "apps"
                width: parent.width
                height: parent.height - 114
                clip: true
                cellWidth: Math.floor(width / 9)
                cellHeight: 54
                model: win.apps
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    width: appGrid.cellWidth
                    height: appGrid.cellHeight

                    McSlot {
                        anchors.centerIn: parent
                        width: 48; height: 48
                        selected: cell.index === win.selIdx
                        onClicked: win.launchAt(cell.index)

                        IconImage {
                            anchors.centerIn: parent
                            source: cell.modelData.icon ? Quickshell.iconPath(cell.modelData.icon, "application-x-executable") : ""
                            implicitSize: 30
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                            onEntered: win.selIdx = cell.index
                        }
                    }
                }
            }

            // MODE 2: Clipboard History indented stone rows
            ListView {
                id: clipList
                visible: win.mode === "clip"
                width: parent.width
                height: parent.height - 114
                clip: true
                spacing: 4
                model: win.clipEntries
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: clipRow
                    required property var modelData
                    required property int index
                    readonly property bool isSel: index === win.selIdx
                    width: ListView.view.width
                    height: 44
                    color: isSel ? "#6B74B8" : "#8B8B8B"
                    Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: isSel ? "#FFFFFF" : "#373737" }
                    Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: isSel ? "#FFFFFF" : "#373737" }
                    Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: isSel ? "#2D335B" : "#FFFFFF" }
                    Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: isSel ? "#2D335B" : "#FFFFFF" }

                    MouseArea {
                        anchors.fill: parent; hoverEnabled: true; cursorShape: modelData.locked ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                        onEntered: win.selIdx = clipRow.index
                        onClicked: win.copyClipAt(clipRow.index)
                    }

                    Column {
                        anchors.left: parent.left; anchors.leftMargin: 10
                        anchors.right: clipBtns.left; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: (clipRow.modelData.favorite ? "★ " : "") + clipRow.modelData.display
                            color: clipRow.modelData.locked ? "#FFFF55" : "#FFFFFF"
                            style: Text.Raised; styleColor: "#222222"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: clipRow.isSel
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: clipRow.modelData.stamp + (clipRow.modelData.isUrl && clipRow.modelData.domain ? ("  •  " + clipRow.modelData.domain) : "")
                            color: clipRow.isSel ? "#E8E8FF" : "#DCDCDC"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 9
                        }
                    }

                    Row {
                        id: clipBtns
                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                        McButton {
                            visible: !clipRow.modelData.locked
                            text: clipRow.modelData.favorite ? "★" : "☆"; minWidth: 24; barHeight: 22; fontSize: 10
                            onClicked: Clipboard.toggleFavorite(clipRow.modelData.id)
                        }
                        McButton {
                            visible: !clipRow.modelData.locked
                            text: "×"; minWidth: 24; barHeight: 22; fontSize: 10
                            onClicked: Clipboard.removeEntry(clipRow.modelData.id)
                        }
                    }
                }

                Text {
                    visible: win.clipEntries.length === 0
                    anchors.centerIn: parent
                    text: "Clipboard is empty"
                    color: "#3F3F3F"; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                }
            }

            // MODE 3: Crafting Table Calculator
            Column {
                visible: win.mode === "calc"
                width: parent.width
                height: parent.height - 114
                spacing: 10

                Rectangle {
                    width: parent.width; height: 92
                    color: "#212121"; border.color: "#000000"; border.width: 2
                    Rectangle { anchors.fill: parent; anchors.margins: 2; color: "transparent"; border.color: "#555555"; border.width: 2 }
                    Column {
                        anchors.centerIn: parent; spacing: 6; width: parent.width - 28
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideLeft
                            text: win.query.trim().length > 0 ? win.query.trim() : "Type an expression above..."
                            color: "#AAAAAA"; font.family: Theme.uiMonoFamily; font.pixelSize: 12
                        }
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: win.calcResult.length > 0 ? ("= " + win.calcResult) : "—"
                            color: win.calcResult.length > 0 ? "#80FF20" : "#555555"
                            style: Text.Outline; styleColor: "#000000"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 28; font.bold: true
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: win.calcResult.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: win.acceptCalc() }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 6
                    Repeater {
                        model: ["2*(3+4)", "15% of 240", "sqrt(144)", "0xff", "pi*2^3"]
                        McButton {
                            required property string modelData
                            text: modelData; minWidth: 82; barHeight: 24; fontSize: 10
                            onClicked: { searchInput.text = modelData; win.query = modelData; searchInput.forceActiveFocus() }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 2; color: "#555555" }

                Text {
                    text: "Recent Results"
                    color: "#3F3F3F"; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                }
                ListView {
                    width: parent.width; height: 140; clip: true; spacing: 4
                    model: win.calcHistory
                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width; height: 28
                        color: "#8B8B8B"; border.color: "#373737"; border.width: 1
                        Text { anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: modelData.expr; color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        Text { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: "= " + modelData.ans; color: "#80FF20"; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Clipboard.copyText(modelData.ans, "CALC", false); ShellState.closePanel() } }
                    }
                }
            }

            // Bottom purple tooltip preview bar
            Item {
                width: parent.width; height: 28
                McTooltip {
                    visible: win.showTip && (
                        (win.mode === "apps" && win.apps.length > 0 && win.selIdx < win.apps.length) ||
                        (win.mode === "clip" && win.clipEntries.length > 0 && win.selIdx < win.clipEntries.length) ||
                        (win.mode === "calc" && win.calcResult.length > 0)
                    )
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: win.mode === "apps"
                        ? ((win.apps[win.selIdx] && win.apps[win.selIdx].name) ? win.apps[win.selIdx].name : "")
                        : (win.mode === "clip"
                            ? ((win.clipEntries[win.selIdx] && win.clipEntries[win.selIdx].display) ? win.clipEntries[win.selIdx].display.slice(0, 38) : "")
                            : ("Result: " + win.calcResult))
                    subText: win.mode === "apps"
                        ? "Click or Enter to launch  •  Tab switches mode"
                        : (win.mode === "clip" ? "Click or Enter to copy" : "Click or Enter to copy result")
                }
                Text {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: win.mode === "apps"
                        ? (win.apps.length + " items")
                        : (win.mode === "clip" ? (win.clipEntries.length + " clips") : "Safe math")
                    color: "#555555"; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                }
            }
        }
    }
}
