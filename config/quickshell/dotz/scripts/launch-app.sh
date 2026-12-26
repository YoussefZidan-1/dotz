#!/usr/bin/env bash
# Single-instance launcher for standalone dotz apps (Settings, Task Manager).
# Reclaims 100% of RAM & VRAM on close instead of living inside the main shell!
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(dirname "$SCRIPT_DIR")"
APP="${1:-}"
ARG="${2:-}"

case "$APP" in
    settings)
        ENTRY="$SHELL_DIR/settings-app.qml"
        [ -n "$ARG" ] && export DOTZ_SETTINGS_SECTION="$ARG"
        ;;
    taskmanager)
        ENTRY="$SHELL_DIR/taskmgr-app.qml"
        ;;
    *)
        echo "Usage: launch-app.sh <settings|taskmanager> [section]" >&2
        exit 1
        ;;
esac

# Toggle off if already running (for taskmanager), or avoid duplicates (for settings)
if pgrep -f "qs -p $ENTRY" >/dev/null 2>&1; then
    if [ "$APP" = "taskmanager" ]; then
        pkill -f "qs -p $ENTRY" 2>/dev/null || true
    fi
    exit 0
fi

export MALLOC_CONF="dirty_decay_ms:0,muzzy_decay_ms:0,background_thread:true,thp:never,metadata_thp:disabled,narenas:2,tcache_max:4096"
export QML_FORCE_DISK_CACHE=1
export QSG_TRANSIENT_IMAGES=1
export QS_NO_RELOAD_POPUP=1

exec qs -p "$ENTRY"
