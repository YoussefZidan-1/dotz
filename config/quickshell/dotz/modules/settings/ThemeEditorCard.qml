import QtQuick
import qs.theme
import qs.core.kit
import "../../utils/colorMath.js" as ColorMath

// Interactive Pure v2 Theme Studio card with live miniature preview & real-time WCAG >= 4.5:1 checks.
// Saves straight to ~/.config/dotz/colors/<id>.json (0600 atomic write) via Theme.saveUserTheme().
SettingCard {
    id: ed
    required property var host
    title: "THEME EDITOR (LIVE WCAG CHECKER)"
    subtitle: "Edit core semantic tokens — derives a full pure v2 palette saved to ~/.config/dotz/colors/."
    titleColor: Theme.gold

    property string editId: ""
    property string editName: "My Custom Theme"
    property string editKind: Theme.isDark ? "dark" : "light"
    property string editDesc: "Custom palette created in dotz Theme Studio."
    property bool isUserTheme: false
    property string statusMsg: ""
    property bool statusOk: true
    property bool confirmDelete: false

    // 10 core semantic color tokens
    property string cBg: String(Theme.bg)
    property string cSurface: String(Theme.surface)
    property string cBorder: String(Theme.border)
    property string cText: String(Theme.text)
    property string cTextDim: String(Theme.textDim)
    property string cAccent: String(Theme.accent)
    property string cSecondary: String(Theme.secondary)
    property string cSuccess: String(Theme.success)
    property string cDanger: String(Theme.danger)
    property string cInfo: String(Theme.info)

    readonly property real rTextBg: ColorMath.contrastRatio(cText, cBg)
    readonly property real rTextSurf: ColorMath.contrastRatio(cText, cSurface)
    readonly property real rDimSurf: ColorMath.contrastRatio(cTextDim, cSurface)
    readonly property string onAccent: ColorMath.bestOn(cAccent, "#14121A", "#F8FAFC")
    readonly property real rOnAccent: ColorMath.contrastRatio(onAccent, cAccent)

    readonly property string slugId: Theme.slugifyThemeId(editId.length > 0 ? editId : editName)

    function loadActive() {
        ed.editName = Theme.name + " Copy"
        ed.editId = ""
        ed.editKind = Theme.isDark ? "dark" : "light"
        ed.editDesc = Theme.description || "Customized from " + Theme.name
        ed.isUserTheme = false
        ed.cBg = ColorMath.normalizeHex(String(Theme.bg), ed.editKind === "light" ? "#F2F4F8" : "#161D3A")
        ed.cSurface = ColorMath.normalizeHex(String(Theme.surface), ed.editKind === "light" ? "#FFFFFF" : "#111730")
        ed.cBorder = ColorMath.normalizeHex(String(Theme.border), "#283766")
        ed.cText = ColorMath.normalizeHex(String(Theme.text), ed.editKind === "light" ? "#181E2E" : "#E8EEF8")
        ed.cTextDim = ColorMath.normalizeHex(String(Theme.textDim), "#7A8CB2")
        ed.cAccent = ColorMath.normalizeHex(String(Theme.accent), "#2149C9")
        ed.cSecondary = ColorMath.normalizeHex(String(Theme.secondary), "#EBC846")
        ed.cSuccess = ColorMath.normalizeHex(String(Theme.success), "#28AD5C")
        ed.cDanger = ColorMath.normalizeHex(String(Theme.danger), "#D93E32")
        ed.cInfo = ColorMath.normalizeHex(String(Theme.info), "#48CBF2")
        ed.confirmDelete = false
        ed.statusMsg = "Loaded current theme."
        ed.statusOk = true
    }

    function autoFixWcag() {
        ed.cText = ColorMath.ensureContrast(ed.cText, ed.cSurface, 4.5)
        ed.cText = ColorMath.ensureContrast(ed.cText, ed.cBg, 4.5)
        ed.cTextDim = ColorMath.ensureContrast(ed.cTextDim, ed.cSurface, 4.5)
        ed.statusMsg = "Adjusted text & muted tokens to pass WCAG >= 4.5:1."
        ed.statusOk = true
    }

    function nudge(key, lighter) {
        const pole = lighter ? "#FFFFFF" : "#000000"
        const next = ColorMath.mix(ed[key], pole, 0.14)
        ed[key] = next
    }

    function coreObj() {
        return {
            bg: ed.cBg, surface: ed.cSurface, border: ed.cBorder,
            text: ed.cText, textDim: ed.cTextDim, accent: ed.cAccent,
            secondary: ed.cSecondary, success: ed.cSuccess, danger: ed.cDanger, info: ed.cInfo
        }
    }

    function badgeFor(ratio) {
        if (ratio >= 7.0) return ratio.toFixed(1) + ":1 AAA"
        if (ratio >= 4.5) return ratio.toFixed(1) + ":1 AA"
        if (ratio >= 3.0) return ratio.toFixed(1) + ":1 LG"
        return ratio.toFixed(1) + ":1 FAIL"
    }

    function colorFor(ratio) {
        if (ratio >= 4.5) return Theme.green
        if (ratio >= 3.0) return Theme.gold
        return Theme.red
    }

    Connections {
        target: Theme
        function onThemeSaved(themeId, ok, msg) {
            if (themeId !== ed.slugId) return
            ed.statusOk = ok
            ed.statusMsg = msg
            if (ok) {
                ed.isUserTheme = true
                ed.editId = themeId
                ed.host.flashSaved()
            }
        }
    }

    Component.onCompleted: ed.loadActive()

    // Metadata row: Kind, Name, ID slug, Description
    Flow {
        width: parent.width
        spacing: 8
        ManiaButton {
            text: "Dark"
            popOut: false; accent: ed.editKind === "dark"; quiet: ed.editKind !== "dark"
            fontSize: 10; barHeight: 24; hPadding: 10; minWidth: 56; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
            onClicked: ed.editKind = "dark"
        }
        ManiaButton {
            text: "Light"
            popOut: false; accent: ed.editKind === "light"; quiet: ed.editKind !== "light"
            fontSize: 10; barHeight: 24; hPadding: 10; minWidth: 56; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
            onClicked: ed.editKind = "light"
        }
        Rectangle {
            width: Math.min(200, Math.max(120, parent.width - 140))
            height: 26; radius: Theme.chromeIsSlanted ? 0 : 4
            color: Theme.surfaceDeep
            border.color: nameIn.activeFocus ? Theme.gold : Theme.gridLine; border.width: 1.5
            TextInput {
                id: nameIn
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: Text.AlignVCenter; clip: true
                color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                text: ed.editName
                onTextChanged: ed.editName = text
            }
        }
        Rectangle {
            width: Math.min(160, Math.max(100, parent.width * 0.25))
            height: 26; radius: Theme.chromeIsSlanted ? 0 : 4
            color: Theme.surfaceDeep
            border.color: idIn.activeFocus ? Theme.cyan : Theme.gridLine; border.width: 1.5
            TextInput {
                id: idIn
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: Text.AlignVCenter; clip: true
                color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                text: ed.editId
                onTextChanged: ed.editId = text
            }
            Text {
                visible: ed.editId.length === 0 && !idIn.activeFocus
                anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter
                text: "id: " + ed.slugId
                color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
            }
        }
    }

    // Live miniature preview + WCAG contrast badges
    Row {
        width: parent.width
        spacing: 12

        // Live preview card
        Rectangle {
            width: Math.min(260, Math.max(180, parent.width * 0.44))
            height: 92
            radius: Theme.chromeIsSlanted ? 0 : 6
            color: ed.cBg
            border.color: ed.cBorder; border.width: 2
            clip: true

            Rectangle {
                x: 8; y: 7; width: parent.width - 16; height: 18
                color: ed.cSurface; border.color: ed.cBorder; border.width: 1
                Rectangle { x: 4; y: 4; width: 22; height: 10; color: ed.cAccent }
                Rectangle { x: 30; y: 4; width: 14; height: 10; color: ed.cBorder }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; y: 4; width: 32; height: 10; color: ed.cSecondary }
            }
            Rectangle {
                x: 8; y: 31; width: parent.width - 16; height: 53
                color: ed.cSurface; border.color: ed.cBorder; border.width: 1
                Text {
                    x: 8; y: 6
                    text: ed.editName || "Preview"
                    color: ed.cText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                    textFormat: Text.PlainText
                }
                Text {
                    x: 8; y: 22
                    text: "Muted subtitle sample"
                    color: ed.cTextDim; font.family: Theme.uiMonoFamily; font.pixelSize: 9
                    textFormat: Text.PlainText
                }
                Row {
                    x: 8; y: 35; spacing: 6
                    Rectangle { width: 26; height: 12; color: ed.cSuccess; Text { anchors.centerIn: parent; text: "OK"; color: ColorMath.bestOn(ed.cSuccess, "#14121A", "#F8FAFC"); font.pixelSize: 8; font.bold: true } }
                    Rectangle { width: 30; height: 12; color: ed.cDanger; Text { anchors.centerIn: parent; text: "ERR"; color: ColorMath.bestOn(ed.cDanger, "#14121A", "#F8FAFC"); font.pixelSize: 8; font.bold: true } }
                    Rectangle { width: 34; height: 12; color: ed.cInfo; Text { anchors.centerIn: parent; text: "INFO"; color: ColorMath.bestOn(ed.cInfo, "#14121A", "#F8FAFC"); font.pixelSize: 8; font.bold: true } }
                    Rectangle { width: 42; height: 12; color: ed.cAccent; Text { anchors.centerIn: parent; text: "APPLY"; color: ed.onAccent; font.pixelSize: 8; font.bold: true } }
                }
            }
        }

        // Live WCAG contrast matrix
        Column {
            width: Math.max(120, parent.width - Math.min(260, Math.max(180, parent.width * 0.44)) - 12)
            spacing: 4
            Repeater {
                model: [
                    { lbl: "Text / BG",      r: ed.rTextBg },
                    { lbl: "Text / Surface", r: ed.rTextSurf },
                    { lbl: "Muted / Surf",   r: ed.rDimSurf },
                    { lbl: "On Accent",      r: ed.rOnAccent }
                ]
                Row {
                    required property var modelData
                    width: parent.width
                    spacing: 8
                    Text {
                        width: Math.max(70, parent.width - 88)
                        text: modelData.lbl
                        color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                    }
                    Text {
                        width: 80; horizontalAlignment: Text.AlignRight
                        text: ed.badgeFor(modelData.r)
                        color: ed.colorFor(modelData.r)
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                }
            }
            ManiaButton {
                text: "AUTO-FIX WCAG"
                popOut: false; quiet: true
                fontSize: 9; barHeight: 20; hPadding: 8; minWidth: 104; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                onClicked: ed.autoFixWcag()
            }
        }
    }

    // 10 core token editors
    Grid {
        width: parent.width
        columns: width >= 540 ? 2 : 1
        columnSpacing: 12
        rowSpacing: 6

        Repeater {
            model: [
                { key: "cBg",        lbl: "Background" },
                { key: "cSurface",   lbl: "Surface" },
                { key: "cBorder",    lbl: "Border" },
                { key: "cText",      lbl: "Text" },
                { key: "cTextDim",   lbl: "Muted Text" },
                { key: "cAccent",    lbl: "Accent" },
                { key: "cSecondary", lbl: "Secondary" },
                { key: "cSuccess",   lbl: "Success" },
                { key: "cDanger",    lbl: "Danger" },
                { key: "cInfo",      lbl: "Info" }
            ]
            Row {
                id: tokRow
                required property var modelData
                width: Math.floor((parent.width - (parent.columns - 1) * 12) / parent.columns)
                spacing: 6
                readonly property string val: String(ed[modelData.key] || "#000000")

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 22; radius: Theme.chromeIsSlanted ? 0 : 4
                    color: tokRow.val
                    border.color: Theme.ink; border.width: 1.5
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 74; elide: Text.ElideRight
                    text: tokRow.modelData.lbl
                    color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 78; height: 22; radius: Theme.chromeIsSlanted ? 0 : 4
                    color: Theme.surfaceDeep
                    border.color: hexIn.activeFocus ? Theme.gold : Theme.gridLine; border.width: 1
                    TextInput {
                        id: hexIn
                        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                        verticalAlignment: Text.AlignVCenter; clip: true
                        color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        text: tokRow.val
                        onEditingFinished: {
                            ed[tokRow.modelData.key] = ColorMath.normalizeHex(text, tokRow.val)
                        }
                    }
                }
                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "-"
                    popOut: false; quiet: true
                    fontSize: 10; barHeight: 20; hPadding: 4; minWidth: 22; slant: 0; shadowSize: 0
                    onClicked: ed.nudge(tokRow.modelData.key, false)
                }
                ManiaButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "+"
                    popOut: false; quiet: true
                    fontSize: 10; barHeight: 20; hPadding: 4; minWidth: 22; slant: 0; shadowSize: 0
                    onClicked: ed.nudge(tokRow.modelData.key, true)
                }
            }
        }
    }

    // Actions row
    Flow {
        width: parent.width
        spacing: 8
        ManiaButton {
            text: "Save & Apply"
            accent: true; popOut: false
            fontSize: 11; barHeight: 26; hPadding: 12; minWidth: 110; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
            onClicked: Theme.saveUserTheme(ed.slugId, ed.editName, ed.editKind, ed.editDesc, ed.coreObj(), true)
        }
        ManiaButton {
            text: "Save Only"
            quiet: true; popOut: false
            fontSize: 10; barHeight: 26; hPadding: 10; minWidth: 84; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
            onClicked: Theme.saveUserTheme(ed.slugId, ed.editName, ed.editKind, ed.editDesc, ed.coreObj(), false)
        }
        ManiaButton {
            text: "Load Active"
            quiet: true; popOut: false
            fontSize: 10; barHeight: 26; hPadding: 10; minWidth: 88; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
            onClicked: ed.loadActive()
        }
        ManiaButton {
            visible: ed.isUserTheme
            text: ed.confirmDelete ? "Confirm Delete" : "Delete"
            danger: ed.confirmDelete
            quiet: !ed.confirmDelete
            popOut: false
            fontSize: 10; barHeight: 26; hPadding: 10; minWidth: 82; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
            onClicked: {
                if (!ed.confirmDelete) {
                    ed.confirmDelete = true
                } else {
                    Theme.deleteUserTheme(ed.slugId)
                    ed.confirmDelete = false
                    ed.isUserTheme = false
                    ed.statusMsg = "Deleted " + ed.slugId + ".json"
                    ed.statusOk = true
                }
            }
        }
        Text {
            visible: ed.statusMsg.length > 0
            text: ed.statusMsg
            color: ed.statusOk ? Theme.green : Theme.red
            font.family: Theme.uiMonoFamily; font.pixelSize: 10
            textFormat: Text.PlainText
        }
    }
}
