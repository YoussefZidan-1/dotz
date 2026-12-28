#!/usr/bin/env bash
# Ensure all dotz state/config files are created owner-only (0600) from creation time
# instead of spawning per-save `chmod 600` subprocesses.
umask 0077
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
# Clean up orphaned cava / taskmgr-probe companion processes (strictly PPID=1 + exact dotz path)
for p in $(pgrep -x cava 2>/dev/null || true); do
    if [ "$(awk '/^PPid:/{print $2}' "/proc/$p/status" 2>/dev/null || true)" = "1" ]; then
        if tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -qF 'dotz-cava.conf'; then
            kill "$p" 2>/dev/null || true
        fi
    fi
done
for p in $(pgrep -x taskmgr-probe 2>/dev/null || true); do
    if [ "$(awk '/^PPid:/{print $2}' "/proc/$p/status" 2>/dev/null || true)" = "1" ]; then
        kill "$p" 2>/dev/null || true
    fi
done

# Native Wi-Fi & Bluetooth Control Center replaces nm-applet (saves ~47 MB RSS!)
# Native WallpaperLayer / DepthWallpaper replaces awww-daemon!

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

# Optional Ultra-Low VRAM Mode (QSG_RENDER_LOOP=basic):
# Halves dedicated VRAM (~49 MB -> ~26 MB) at the cost of ~+15 MB Private_Dirty
# and potential frame hitching under heavy simultaneous animations.
if [ "${DOTZ_LOW_VRAM:-0}" = "1" ] || [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/dotz/low-vram" ]; then
    export QSG_RENDER_LOOP=basic
fi

# Hide Quickshell's default unstyled reload popup
export QS_NO_RELOAD_POPUP=1

exec qs -p "$SHELL_DIR" "$@"
