#!/usr/bin/env bash
# Launch dotz Quickshell with aggressive jemalloc RSS reclamation:
# jemalloc reads MALLOC_CONF BEFORE main(), so freed pages from closed overlays
# are returned straight to Linux immediately instead of idling for 10 seconds.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(dirname "$SCRIPT_DIR")"

# Ensure the Wayland StatusNotifierItem WiFi tray applet is running so it
# appears in the bar's utility dock (BarUtilityDock.qml -> SystemTray.items).
if command -v nm-applet >/dev/null 2>&1 && ! pgrep -x nm-applet >/dev/null 2>&1; then
    nohup nm-applet --indicator >/dev/null 2>&1 &
fi

if ! command -v qs >/dev/null 2>&1; then
    echo "dotz: 'qs' (Quickshell) not found in PATH. Install quickshell first." >&2
    exit 1
fi

export MALLOC_CONF="dirty_decay_ms:0,muzzy_decay_ms:0,background_thread:true"
exec qs -p "$SHELL_DIR" "$@"
