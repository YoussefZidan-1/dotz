//@ pragma UseQApplication
//@ pragma DropExpensiveFonts
//@ pragma Env QML_FORCE_DISK_CACHE=1
//@ pragma Env QSG_TRANSIENT_IMAGES=1
import QtQuick
import Quickshell
import qs.services
import qs.modules

// True standalone Task Manager process (`qs -p taskmgr-app.qml`).
// Exits cleanly when closed -> OS reclaims 100% of RAM & VRAM immediately!
ShellRoot {
    Component.onCompleted: {
        TaskMgr.open = true
    }

    Connections {
        target: TaskMgr
        function onOpenChanged() {
            if (!TaskMgr.open) Qt.quit()
        }
    }

    TaskManager {}
}
