#!/usr/bin/env bash
# Build all native C11 helper binaries for dotz in one fast command.
# Binaries stay gitignored (architecture/ABI-specific) and rebuild cleanly per machine.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFLAGS=(-std=c11 -O2 -Wall -Wextra -Werror -D_POSIX_C_SOURCE=200809L)

build() {
  local name="$1" out="$2" src="$3"
  shift 3
  if gcc "${CFLAGS[@]}" -o "$out" "$src" "$@"; then
    printf "  ✓ built %s\n" "$name"
  else
    printf "  ✗ failed %s\n" "$name" >&2
    return 1
  fi
}

echo "Building dotz native C11 helpers..."
build taskmgr-probe "$SCRIPT_DIR/taskmgr-probe/taskmgr-probe" "$SCRIPT_DIR/taskmgr-probe/taskmgr-probe.c"
build dotz-theme    "$SCRIPT_DIR/theme-engine/dotz-theme"   "$SCRIPT_DIR/theme-engine/dotz-theme.c" -lm -lpng -ljpeg -lwebp
build dotz-vault    "$SCRIPT_DIR/dotz-vault/dotz-vault"     "$SCRIPT_DIR/dotz-vault/dotz-vault.c" -lsodium
build dotz-palette  "$SCRIPT_DIR/extract-palette/dotz-palette" "$SCRIPT_DIR/extract-palette/dotz-palette.c" -lpng -ljpeg -lwebp -lm
build dotz-mask     "$SCRIPT_DIR/depth-mask/dotz-mask"      "$SCRIPT_DIR/depth-mask/dotz-mask.c" -lpng -ljpeg -lwebp -lm
build dotz-clip     "$SCRIPT_DIR/dotz-clip/dotz-clip"       "$SCRIPT_DIR/dotz-clip/dotz-clip.c" -lpng -ljpeg -lwebp -lsodium -lm
build dotz-discover "$SCRIPT_DIR/dotz-discover/dotz-discover" "$SCRIPT_DIR/dotz-discover/dotz-discover.c" -lm

if pkg-config --exists libcurl 2>/dev/null; then
  build dotz-link "$SCRIPT_DIR/dotz-link/dotz-link" "$SCRIPT_DIR/dotz-link/dotz-link.c" -lcurl -lpng -ljpeg -lwebp -lsodium -lm
else
  printf "  ! skipped dotz-link (libcurl dev headers missing; Python fallback will be used)\n"
fi
