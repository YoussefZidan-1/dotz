#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(dirname "$SCRIPT_DIR")"

# Clean up any orphaned clipboard watchers left by a previous qs restart
pkill -f '__DOTZ_CLIP__' 2>/dev/null || true

if command -v nm-applet >/dev/null 2>&1 && ! pgrep -x nm-applet >/dev/null 2>&1; then
    nohup nm-applet --indicator >/dev/null 2>&1 &
fi

if ! command -v qs >/dev/null 2>&1; then
    echo "dotz: 'qs' (Quickshell) not found in PATH. Install quickshell first." >&2
    exit 1
fi

export MALLOC_CONF="dirty_decay_ms:0,muzzy_decay_ms:0,background_thread:true,thp:never"
export QML_FORCE_DISK_CACHE=1
export QSG_TRANSIENT_IMAGES=1
export QSG_ATLAS_WIDTH=1024
export QSG_ATLAS_HEIGHT=1024
export QSG_ATLAS_SIZE_LIMIT=256

exec qs -p "$SHELL_DIR" "$@"
