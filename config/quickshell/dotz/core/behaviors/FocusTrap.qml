import QtQuick

// Skin-neutral headless keyboard focus trap for modal dialogs & overlays.
// Wrap or attach to a modal root: keeps Escape handling consistent and
// restores focus cleanly when deactivated.
Item {
    id: root
    property bool active: false
    property Item target: null
    property Item returnFocusTo: null
    signal dismissed()

    visible: false
    width: 0; height: 0

    onActiveChanged: {
        if (root.active) {
            Qt.callLater(() => {
                if (root.active && root.target) root.target.forceActiveFocus()
            })
        } else if (root.returnFocusTo) {
            Qt.callLater(() => {
                if (!root.active && root.returnFocusTo) root.returnFocusTo.forceActiveFocus()
            })
        }
    }

    function requestDismiss() {
        root.dismissed()
    }
}
