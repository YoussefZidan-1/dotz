#!/usr/bin/env bash
# Launch dotz Quickshell with aggressive jemalloc RSS reclamation:
# jemalloc reads MALLOC_CONF BEFORE main(), so freed pages from closed overlays
# are returned straight to Linux immediately instead of idling for 10 seconds.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(dirname "$SCRIPT_DIR")"
export MALLOC_CONF="dirty_decay_ms:0,muzzy_decay_ms:0,background_thread:true"
exec qs -p "$SHELL_DIR" "$@"
