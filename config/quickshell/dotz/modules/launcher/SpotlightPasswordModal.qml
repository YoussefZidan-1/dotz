import QtQuick
import qs.theme
import qs.components

// Inline password modal for locking, unlocking, or removing protection on
// sensitive Clipboard Favorites vault entries inside Spotlight.
Item {
    id: modal

    property string kind: "unlock"   // "set", "unlock", "removelock"
    property string errorText: ""
    property real shakeX: 0
    property alias passwordText: pwInput.text

    signal submitted(string password)
    signal cancelled()

    function focusInput() { pwInput.forceActiveFocus() }
    function clear() { pwInput.text = "" }

    transform: Translate { x: modal.shakeX }

    Slant {
        anchors.fill: parent
        slant: 12
        fill: modal.errorText.length > 0 ? Theme.red : Theme.blue
        borderColor: Theme.gold
        borderWidth: 2.5
        shadowVisible: true
        shadowColor: Theme.ink
        shadowX: 4
        shadowY: 4
        padLeft: 14
        padRight: 10

        Row {
            anchors.fill: parent
            spacing: 10

            PixelIcon {
                anchors.verticalCenter: parent.verticalCenter
                kind: "lock"
                size: 22
                color: Theme.gold
                accentColor: Theme.goldDeep
            }

            Rectangle {
                width: Math.max(120, parent.width - 216)
                height: 30
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.ink
                border.color: pwInput.activeFocus ? Theme.gold : Theme.muted
                border.width: 2

                TextInput {
                    id: pwInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.gold
                    echoMode: TextInput.Password
                    passwordCharacter: "●"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 15
                    clip: true
                    onAccepted: modal.submitted(pwInput.text)
                    Keys.onEscapePressed: (e) => { modal.cancelled(); e.accepted = true }
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pwInput.text.length === 0
                    text: modal.errorText.length > 0
                        ? modal.errorText
                        : (modal.kind === "set"
                            ? "Set vault password..."
                            : (modal.kind === "removelock" ? "Password to remove lock..." : "Enter vault password..."))
                    color: modal.errorText.length > 0 ? Theme.gold : Theme.textPlaceholder
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                }
            }

            ManiaButton {
                anchors.verticalCenter: parent.verticalCenter
                text: modal.kind === "set" ? "LOCK" : (modal.kind === "removelock" ? "CLEAR" : "OPEN")
                accent: true
                fontSize: 12
                barHeight: 24
                popRoom: 8
                minWidth: 66
                slant: 6
                shadowSize: 2
                onClicked: modal.submitted(pwInput.text)
            }

            ManiaButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "ESC"
                danger: true
                fontSize: 11
                barHeight: 24
                popRoom: 8
                minWidth: 50
                slant: 6
                shadowSize: 2
                onClicked: modal.cancelled()
            }
        }
    }
}
