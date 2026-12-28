import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services

// Clean frosted Spotlight launcher for Dotz OS powered 100% by SpotlightEngine
// (Apps, Emoji, Kaomoji, Clipboard, Calc + Unit Converter, Commands).
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: Qt.alpha(Theme.dim, 0.35)
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-os-spotlight"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property string mode: "apps"
    property int selected: 0
    property var results: []
    property bool pwOpen: false
    property int pwTargetId: -1
    property string pwError: ""

    function openPwPrompt(id) {
        win.pwTargetId = id
        win.pwError = ""
        pwInput.text = ""
        win.pwOpen = true
        pwInput.forceActiveFocus()
    }

    function closePwPrompt() {
        win.pwOpen = false
        win.pwTargetId = -1
        win.pwError = ""
        pwInput.text = ""
        searchInput.forceActiveFocus()
    }

    function submitPwPrompt() {
        const id = win.pwTargetId
        const pw = pwInput.text
        if (id < 0) return
        SpotlightEngine.submitVaultPasswordAsync("unlock", id, pw, function(r) {
            if (r && r.ok) {
                win.closePwPrompt()
                win.rebuild()
            } else {
                win.pwError = (r && r.error) ? r.error : "Wrong password"
                pwInput.selectAll()
                pwInput.forceActiveFocus()
            }
        })
    }

    function prefixedQuery(txt) {
        const raw = String(txt || "")
        if (win.mode === "emoji" && !raw.startsWith(":")) return ":" + raw
        if (win.mode === "kaomoji" && !raw.toLowerCase().startsWith("kao ")) return "kao " + raw
        if (win.mode === "clipboard" && !raw.startsWith("clip ")) return "clip " + raw
        if (win.mode === "cmd" && !raw.startsWith(">")) return "> " + raw
        return raw
    }

    function rebuild() {
        const res = SpotlightEngine.query(win.prefixedQuery(searchInput.text))
        win.results = (res && Array.isArray(res.results)) ? res.results : []
        win.selected = 0
    }

    function activateCurrent() {
        if (win.results.length === 0) return
        const row = win.results[Math.max(0, Math.min(win.selected, win.results.length - 1))]
        if (!row) return
        const stayOpen = SpotlightEngine.activate(row, function(id) { win.openPwPrompt(id) })
        if (!stayOpen && win.mode !== "clipboard" && win.mode !== "fav" && !win.pwOpen) ShellState.closePanel()
        else if (!win.pwOpen) win.rebuild()
    }

    Component.onCompleted: {
        Clipboard.lockAll()
        const pref = String(ShellState.launcherPrefix || "")
        if (pref.startsWith("clip") || pref.startsWith("fav")) win.mode = "clipboard"
        else if (pref.startsWith(":")) { win.mode = "emoji"; SpotlightEngine.ensureEmojisLoaded() }
        else if (pref.startsWith("kao")) { win.mode = "kaomoji"; SpotlightEngine.ensureKaomojisLoaded() }
        else if (pref.startsWith(">")) win.mode = "cmd"
        win.rebuild()
        searchInput.forceActiveFocus()
    }
    Component.onDestruction: Clipboard.lockAll()

    Connections {
        target: SpotlightEngine
        function onDataVersionChanged() { win.rebuild() }
    }
    Connections {
        target: Clipboard
        function onMetaVersionChanged() { if (win.mode === "clipboard") win.rebuild() }
        function onUnlockVersionChanged() { if (win.mode === "clipboard") win.rebuild() }
    }
    Connections {
        target: Clipboard.model
        function onCountChanged() { if (win.mode === "clipboard") win.rebuild() }
    }

    MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(80, parent.height * 0.16)
        width: Math.min(640, parent.width - 48)
        height: Math.min(480, 108 + Math.max(1, Math.min(7, win.results.length)) * 48)
        radius: 18
        color: Qt.alpha(Theme.panel, 0.94)
        border.color: Qt.alpha(Theme.outline, 0.8)
        border.width: 1
        clip: true

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent; anchors.margins: 14; spacing: 10

            // Search input row
            Rectangle {
                width: parent.width; height: 42; radius: 12
                color: Qt.alpha(Theme.tagFill, 0.72)
                border.color: searchInput.activeFocus ? Theme.blue : Qt.alpha(Theme.outline, 0.45)
                border.width: 1
                TextInput {
                    id: searchInput
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                    verticalAlignment: Text.AlignVCenter; clip: true
                    color: Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 16
                    onTextChanged: win.rebuild()
                    Keys.onEscapePressed: {
                        if (win.pwOpen) win.closePwPrompt()
                        else ShellState.closePanel()
                    }
                    Keys.onReturnPressed: win.activateCurrent()
                    Keys.onDownPressed: { if (win.results.length > 0) win.selected = (win.selected + 1) % win.results.length }
                    Keys.onUpPressed: { if (win.results.length > 0) win.selected = (win.selected - 1 + win.results.length) % win.results.length }
                }
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter
                    visible: searchInput.text.length === 0
                    text: "Search apps, math, 100 km to mi, commands..."
                    color: Theme.textPlaceholder; font.family: Theme.bodyFamily; font.pixelSize: 14
                }
            }

            // Mode pills
            Row {
                spacing: 6
                Repeater {
                    model: [
                        { id: "apps",      l: "Apps" },
                        { id: "clipboard", l: "Clipboard" },
                        { id: "emoji",     l: "Emoji" },
                        { id: "kaomoji",   l: "Kaomoji" },
                        { id: "cmd",       l: "Commands" }
                    ]
                    Rectangle {
                        required property var modelData
                        width: mTxt.implicitWidth + 20; height: 24; radius: 12
                        color: win.mode === modelData.id ? Theme.blue : Qt.alpha(Theme.tagFill, 0.7)
                        Text { id: mTxt; anchors.centerIn: parent; text: modelData.l; color: win.mode === modelData.id ? Theme.white : Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 11; font.weight: Font.Medium }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.mode = modelData.id
                                if (win.mode === "emoji") SpotlightEngine.ensureEmojisLoaded()
                                if (win.mode === "kaomoji") SpotlightEngine.ensureKaomojisLoaded()
                                win.rebuild()
                                searchInput.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            // Inline frosted glass Vault password bar
            Rectangle {
                visible: win.pwOpen
                width: parent.width
                height: 40
                radius: 10
                color: Qt.alpha(Theme.surfaceDark, 0.92)
                border.color: win.pwError.length > 0 ? Theme.red : Theme.blue
                border.width: 1

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Vault"
                        color: Theme.gold
                        font.family: Theme.bodyFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    TextInput {
                        id: pwInput
                        width: Math.max(80, parent.width - 170)
                        height: parent.height
                        verticalAlignment: Text.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        color: Theme.uiText
                        font.family: Theme.bodyFamily
                        font.pixelSize: 13
                        clip: true
                        onAccepted: win.submitPwPrompt()
                        Keys.onEscapePressed: (e) => { win.closePwPrompt(); e.accepted = true }

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: pwInput.text.length === 0
                            text: win.pwError.length > 0 ? win.pwError : "Enter vault password..."
                            color: win.pwError.length > 0 ? Theme.red : Theme.textPlaceholder
                            font.family: Theme.bodyFamily
                            font.pixelSize: 12
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 56; height: 26; radius: 7
                        color: Theme.blue
                        Text { anchors.centerIn: parent; text: "Unlock"; color: Theme.white; font.family: Theme.bodyFamily; font.pixelSize: 11; font.weight: Font.Medium }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.submitPwPrompt() }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 52; height: 26; radius: 7
                        color: Qt.alpha(Theme.tagFill, 0.85)
                        Text { anchors.centerIn: parent; text: "Cancel"; color: Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 11 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.closePwPrompt() }
                    }
                }
            }

            // Results list
            ListView {
                width: parent.width
                height: Math.max(48, parent.height - (win.pwOpen ? 136 : 86))
                clip: true
                model: win.results
                currentIndex: win.selected
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: ListView.view.width; height: 46; radius: 10
                    color: index === win.selected ? Qt.alpha(Theme.blue, 0.24) : "transparent"
                    border.color: index === win.selected ? Theme.blue : "transparent"; border.width: 1
                    Row {
                        anchors.left: parent.left; anchors.leftMargin: 12
                        anchors.right: parent.right; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Rectangle {
                            visible: modelData.kind === "clip" && !(modelData.locked && !modelData.unlocked) && (modelData.isImage || modelData.isUrl || (modelData.clipType === "color" && !!modelData.colorInfo))
                            width: modelData.isImage ? 38 : 26
                            height: 26
                            radius: modelData.isUrl ? 13 : 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: (modelData.clipType === "color" && modelData.colorInfo) ? modelData.colorInfo.hex : (modelData.isUrl && modelData.darkIcon ? Theme.white : Qt.alpha(Theme.tagFill, 0.8))
                            border.color: Qt.alpha(Theme.outline, 0.5); border.width: 1
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: modelData.isUrl ? 3 : 0
                                visible: modelData.isImage || (modelData.isUrl && modelData.previewPath && modelData.previewPath.length > 0)
                                source: modelData.isImage
                                    ? (modelData.thumbPath ? ("file://" + modelData.thumbPath) : "")
                                    : (modelData.previewPath ? ("file://" + modelData.previewPath) : "")
                                sourceSize.width: 72; sourceSize.height: 72
                                fillMode: modelData.isImage ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                smooth: true; asynchronous: true; cache: true
                            }
                        }

                        Column {
                            width: parent.width - (modelData.kind === "clip" && !(modelData.locked && !modelData.unlocked) && (modelData.isImage || modelData.isUrl || (modelData.clipType === "color" && !!modelData.colorInfo)) ? (modelData.isImage ? 48 : 36) : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            Text {
                                text: {
                                    if (modelData.kind === "clip") {
                                        if (modelData.locked && !modelData.unlocked) return "Locked Vault Item"
                                        if (modelData.isImage) return String(modelData.ocrText || ("Image " + (modelData.imgWidth ? (modelData.imgWidth + "×" + modelData.imgHeight) : "PNG"))).replace(/\s+/g, " ").trim()
                                        if (modelData.isUrl && modelData.linkTitle) return String(modelData.linkTitle)
                                        return String(modelData.text || "").replace(/\s+/g, " ").trim()
                                    }
                                    return String(modelData.name || modelData.title || modelData.text || "")
                                }
                                color: Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 13; font.weight: Font.Medium
                                elide: Text.ElideRight; width: parent.width; textFormat: Text.PlainText
                            }
                            Text {
                                visible: text.length > 0
                                text: {
                                    if (modelData.kind === "clip") {
                                        if (modelData.isImage && modelData.imgWidth) return modelData.stamp + " • " + modelData.imgWidth + "×" + modelData.imgHeight + (modelData.ocrText ? " • OCR" : "")
                                        return String(modelData.stamp || "") + (modelData.domain ? (" • " + modelData.domain) : "")
                                    }
                                    return String(modelData.sub || modelData.desc || "")
                                }
                                color: Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 10
                                elide: Text.ElideRight; width: parent.width; textFormat: Text.PlainText
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: win.selected = index
                        onClicked: { win.selected = index; win.activateCurrent() }
                    }
                }
            }
        }
    }
}
