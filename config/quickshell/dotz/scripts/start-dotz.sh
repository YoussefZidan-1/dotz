#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(dirname "$SCRIPT_DIR")"

if ! command -v qs >/dev/null 2>&1; then
    echo "dotz: 'qs' (Quickshell) not found in PATH. Install quickshell first." >&2
    exit 1
fi

# Clean up any orphaned __DOTZ_CLIP__ wl-paste watchers WITHOUT touching cliphist or self
for p in $(pgrep -x wl-paste 2>/dev/null || true); do
    if tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -qF '__DOTZ_CLIP__'; then
        kill "$p" 2>/dev/null || true
    fi
done

# Optional Wi-Fi tray applet (set DOTZ_NO_NM_APPLET=1 to save ~38 MB RSS)
if [ "${DOTZ_NO_NM_APPLET:-0}" != "1" ] && command -v nm-applet >/dev/null 2>&1 && ! pgrep -x nm-applet >/dev/null 2>&1; then
    nohup nm-applet --indicator >/dev/null 2>&1 &
fi

# jemalloc: return freed 4 KB pages immediately, never pin 2 MB THP hugepages,
# cap arenas (default is 4x cores!) & trim per-thread tcache (default 32 KB/thread)
export MALLOC_CONF="dirty_decay_ms:0,muzzy_decay_ms:0,background_thread:true,thp:never,metadata_thp:disabled,narenas:2,tcache_max:4096"

# glibc fallback (ignored if linked against jemalloc; helps Fedora/Debian/Ubuntu users)
export MALLOC_ARENA_MAX=2
export MALLOC_TRIM_THRESHOLD_=65536

# Qt 6 / QML / Scene Graph memory & startup tuning
export QML_FORCE_DISK_CACHE=1
export QSG_TRANSIENT_IMAGES=1
export QSG_ATLAS_WIDTH=1024
export QSG_ATLAS_HEIGHT=1024
export QSG_ATLAS_SIZE_LIMIT=256

# Mesa shader disk cache cap (keeps ~/.cache/mesa_shader_cache bounded)
export MESA_SHADER_CACHE_MAX_SIZE=64M

# Hide Quickshell's default unstyled reload popup
export QS_NO_RELOAD_POPUP=1

exec qs -p "$SHELL_DIR" "$@"
