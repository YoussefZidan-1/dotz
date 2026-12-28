import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import "components"

// Authentic Minecraft System Tray DBusMenu popup (keeps ancestor QsMenuOpeners alive!).
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-tray"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property int stackDepth: 0
    property var submenuHandles: []
    property var submenuTitles: []
    readonly property string currentTitle: (stackDepth > 0 && stackDepth <= submenuTitles.length)
        ? submenuTitles[stackDepth - 1]
        : (ShellState.trayMenuTitle || "Menu")

    function cleanLabel(s) {
        return String(s || "").replace(/&(.)/g, "$1")
    }

    function pushSubmenu(handle, title) {
        const hs = win.submenuHandles.slice(0, win.stackDepth)
        const ts = win.submenuTitles.slice(0, win.stackDepth)
        hs.push(handle)
        ts.push(win.cleanLabel(title || "Submenu"))
        win.submenuHandles = hs
        win.submenuTitles = ts
        win.stackDepth++
    }

    function popSubmenu() {
        if (win.stackDepth > 0) win.stackDepth--
        else ShellState.closePanel()
    }

    Component.onCompleted: keyScope.forceActiveFocus()

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.42
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: win.popSubmenu()

        McPanel {
            id: trayPanel
            width: 300
            height: Math.min(440, Math.max(140, 82 + activeH))
            x: Math.max(16, Math.min(parent.width - width - 16, ShellState.trayMenuX > 0 ? (ShellState.trayMenuX - width * 0.5) : (parent.width - width - 24)))
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 98
            pad: 10
            property real activeH: 180

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                spacing: 8

                Item {
                    width: parent.width; height: 24
                    McButton {
                        visible: win.stackDepth > 0
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: "‹"; minWidth: 26; barHeight: 22; fontSize: 12
                        onClicked: win.popSubmenu()
                    }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 64
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: win.currentTitle
                        textFormat: Text.PlainText
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 12
                        font.bold: true
                    }
                    McButton {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "×"; minWidth: 24; barHeight: 22; fontSize: 11
                        onClicked: ShellState.closePanel()
                    }
                }

                Rectangle { width: parent.width; height: 2; color: Theme.gridLine }

                Item {
                    id: pagesArea
                    width: parent.width
                    height: Math.max(40, parent.height - 44)

                    Repeater {
                        model: win.stackDepth + 1
                        Item {
                            id: lvlPage
                            required property int index
                            readonly property bool isTop: index === win.stackDepth
                            readonly property var handle: index === 0
                                ? ShellState.trayMenuHandle
                                : (index - 1 < win.submenuHandles.length ? win.submenuHandles[index - 1] : null)
                            anchors.fill: parent
                            visible: isTop

                            QsMenuOpener {
                                id: opener
                                menu: lvlPage.handle
                            }

                            ListView {
                                id: mList
                                anchors.fill: parent
                                clip: true
                                spacing: 4
                                model: opener.children
                                boundsBehavior: Flickable.StopAtBounds
                                onContentHeightChanged: {
                                    if (lvlPage.isTop) trayPanel.activeH = Math.max(44, contentHeight)
                                }

                                delegate: Item {
                                    id: mRow
                                    required property var modelData
                                    width: ListView.view.width
                                    height: modelData && modelData.isSeparator ? 8 : 28

                                    Rectangle {
                                        visible: !!(mRow.modelData && mRow.modelData.isSeparator)
                                        anchors.centerIn: parent
                                        width: parent.width - 8; height: 2
                                        color: Theme.gridLine
                                    }

                                    Item {
                                        visible: !!(mRow.modelData && !mRow.modelData.isSeparator)
                                        width: parent.width
                                        height: 26
                                        readonly property bool isEn: !!(mRow.modelData && mRow.modelData.enabled)
                                        readonly property bool isChk: !!(mRow.modelData && mRow.modelData.checkState === Qt.Checked)
                                        readonly property bool isRadio: !!(mRow.modelData && mRow.modelData.buttonType === QsMenuButtonType.RadioButton)
                                        readonly property bool hasIco: !!(mRow.modelData && mRow.modelData.icon && mRow.modelData.icon.length > 0)
                                        opacity: isEn ? 1.0 : 0.45

                                        McButton {
                                            anchors.fill: parent
                                            barHeight: 26
                                            fontSize: 10
                                            enabled: parent.isEn
                                            text: ""
                                            onClicked: {
                                                const ent = mRow.modelData
                                                if (!ent || !ent.enabled) return
                                                if (ent.hasChildren) {
                                                    win.pushSubmenu(ent, win.cleanLabel(ent.text))
                                                } else {
                                                    try { ent.triggered() } catch (e) {}
                                                    ShellState.closePanel()
                                                }
                                            }
                                        }

                                        Row {
                                            anchors.left: parent.left; anchors.leftMargin: 10
                                            anchors.right: parent.right; anchors.rightMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 6

                                            Rectangle {
                                                visible: mRow.modelData && mRow.modelData.checkState === Qt.Checked
                                                width: 8; height: 8
                                                radius: (mRow.modelData && mRow.modelData.buttonType === QsMenuButtonType.RadioButton) ? 4 : 0
                                                color: Theme.green
                                                border.color: Theme.ink
                                                border.width: 1
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            IconImage {
                                                visible: !!(mRow.modelData && mRow.modelData.icon && mRow.modelData.icon.length > 0)
                                                source: (mRow.modelData && mRow.modelData.icon) ? mRow.modelData.icon : ""
                                                implicitSize: 14
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            Text {
                                                width: Math.max(40, parent.width - (mRow.modelData && mRow.modelData.hasChildren ? 14 : 0) - (mRow.modelData && mRow.modelData.checkState === Qt.Checked ? 14 : 0) - (mRow.modelData && mRow.modelData.icon && mRow.modelData.icon.length > 0 ? 20 : 0))
                                                text: mRow.modelData ? win.cleanLabel(mRow.modelData.text) : ""
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                                color: "#FFFFFF"
                                                font.family: Theme.uiMonoFamily
                                                font.pixelSize: 10
                                                font.bold: true
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            Text {
                                                visible: !!(mRow.modelData && mRow.modelData.hasChildren)
                                                text: "›"
                                                color: Theme.gold
                                                font.family: Theme.uiMonoFamily
                                                font.pixelSize: 12
                                                font.bold: true
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
