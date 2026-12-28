import QtQuick
import qs.theme
import qs.components

// Reusable inline 2-step confirmation button for destructive Settings actions.
// First click arms for 3.5s ("Click again to confirm"); second click emits confirmed().
ManiaButton {
    id: btn

    property string confirmText: "Click Again to Confirm"
    property int confirmTimeoutMs: 3500
    property bool armed: false
    property string _idleText: ""

    signal confirmed()

    Component.onCompleted: _idleText = btn.text
    onTextChanged: if (!btn.armed) _idleText = btn.text

    danger: true
    popOut: false
    fontSize: 11
    barHeight: 26
    hPadding: 10
    minWidth: 112
    slant: Theme.chromeIsSlanted ? 5 : 0
    shadowSize: 1

    readonly property string displayText: btn.armed ? btn.confirmText : btn._idleText
    onArmedChanged: {
        if (btn.armed) {
            btn.text = btn.confirmText
            disarmTimer.restart()
        } else {
            disarmTimer.stop()
            btn.text = btn._idleText
        }
    }

    onClicked: {
        if (!btn.armed) {
            btn._idleText = btn.text
            btn.armed = true
        } else {
            btn.armed = false
            btn.confirmed()
        }
    }

    Timer {
        id: disarmTimer
        interval: btn.confirmTimeoutMs
        onTriggered: btn.armed = false
    }
}
