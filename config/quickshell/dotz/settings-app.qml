//@ pragma UseQApplication
//@ pragma DropExpensiveFonts
//@ pragma Env QML_FORCE_DISK_CACHE=1
//@ pragma Env QSG_TRANSIENT_IMAGES=1
import QtQuick
import Quickshell
import qs.services
import qs.modules

// True standalone Settings process (`qs -p settings-app.qml`).
// Exits cleanly when closed -> OS reclaims 100% of RAM & VRAM immediately!
ShellRoot {
    Component.onCompleted: {
        const sec = Quickshell.env("DOTZ_SETTINGS_SECTION") || ""
        if (sec) ShellState.settingsSection = sec
        ShellState.settingsOpen = true
    }

    Connections {
        target: ShellState
        function onSettingsOpenChanged() {
            if (!ShellState.settingsOpen) Qt.quit()
        }
    }

    SettingsWindow {}
}
