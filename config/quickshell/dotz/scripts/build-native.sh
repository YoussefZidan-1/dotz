#!/usr/bin/env bash
# Build all native C11 helper binaries for dotz in one fast command.
# Binaries stay gitignored (architecture/ABI-specific) and rebuild cleanly per machine.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFLAGS=(-std=c11 -O2 -Wall -Wextra -Werror -D_POSIX_C_SOURCE=200809L)
FORCE_REBUILD=0

for arg in "$@"; do
  case "$arg" in
    --force|--rebuild) FORCE_REBUILD=1 ;;
    -h|--help)
      echo "Usage: $(basename "$0") [--rebuild]"
      exit 0
      ;;
  esac
done

hint_for() {
  local name="$1"
  local mgr="your package manager"
  if command -v pacman >/dev/null 2>&1; then mgr="pacman"
  elif command -v dnf >/dev/null 2>&1; then mgr="dnf"
  elif command -v apt-get >/dev/null 2>&1; then mgr="apt"
  elif command -v zypper >/dev/null 2>&1; then mgr="zypper"
  elif command -v xbps-install >/dev/null 2>&1; then mgr="xbps"
  elif command -v apk >/dev/null 2>&1; then mgr="apk"
  fi
  case "$name" in
    taskmgr-probe|dotz-discover)
      case "$mgr" in
        pacman) echo "Hint: sudo pacman -S gcc" ;;
        dnf)    echo "Hint: sudo dnf install gcc" ;;
        apt)    echo "Hint: sudo apt install gcc libc6-dev" ;;
        zypper) echo "Hint: sudo zypper install gcc" ;;
        xbps)   echo "Hint: sudo xbps-install -S gcc" ;;
        apk)    echo "Hint: sudo apk add gcc musl-dev" ;;
        *)      echo "Hint: install a C11 compiler (gcc) and standard C/math headers" ;;
      esac ;;
    dotz-vault)
      case "$mgr" in
        pacman) echo "Hint: sudo pacman -S libsodium" ;;
        dnf)    echo "Hint: sudo dnf install libsodium-devel" ;;
        apt)    echo "Hint: sudo apt install libsodium-dev" ;;
        zypper) echo "Hint: sudo zypper install libsodium-devel" ;;
        xbps)   echo "Hint: sudo xbps-install -S libsodium-devel" ;;
        apk)    echo "Hint: sudo apk add libsodium-dev" ;;
        *)      echo "Hint: install libsodium development headers" ;;
      esac ;;
    dotz-theme|dotz-palette|dotz-mask)
      case "$mgr" in
        pacman) echo "Hint: sudo pacman -S libpng libjpeg-turbo libwebp" ;;
        dnf)    echo "Hint: sudo dnf install libpng-devel libjpeg-turbo-devel libwebp-devel" ;;
        apt)    echo "Hint: sudo apt install libpng-dev libjpeg-dev libwebp-dev" ;;
        zypper) echo "Hint: sudo zypper install libpng16-devel libjpeg-turbo-devel libwebp-devel" ;;
        xbps)   echo "Hint: sudo xbps-install -S libpng-devel libjpeg-turbo-devel libwebp-devel" ;;
        apk)    echo "Hint: sudo apk add libpng-dev libjpeg-turbo-dev libwebp-dev" ;;
        *)      echo "Hint: install libpng, libjpeg-turbo, and libwebp development headers" ;;
      esac ;;
    dotz-clip)
      case "$mgr" in
        pacman) echo "Hint: sudo pacman -S libpng libjpeg-turbo libwebp libsodium" ;;
        dnf)    echo "Hint: sudo dnf install libpng-devel libjpeg-turbo-devel libwebp-devel libsodium-devel" ;;
        apt)    echo "Hint: sudo apt install libpng-dev libjpeg-dev libwebp-dev libsodium-dev" ;;
        zypper) echo "Hint: sudo zypper install libpng16-devel libjpeg-turbo-devel libwebp-devel libsodium-devel" ;;
        xbps)   echo "Hint: sudo xbps-install -S libpng-devel libjpeg-turbo-devel libwebp-devel libsodium-devel" ;;
        apk)    echo "Hint: sudo apk add libpng-dev libjpeg-turbo-dev libwebp-dev libsodium-dev" ;;
        *)      echo "Hint: install libpng, libjpeg-turbo, libwebp, and libsodium development headers" ;;
      esac ;;
    dotz-link)
      case "$mgr" in
        pacman) echo "Hint: sudo pacman -S curl pkgconf libpng libjpeg-turbo libwebp libsodium" ;;
        dnf)    echo "Hint: sudo dnf install libcurl-devel pkgconf-pkg-config libpng-devel libjpeg-turbo-devel libwebp-devel libsodium-devel" ;;
        apt)    echo "Hint: sudo apt install libcurl4-openssl-dev pkg-config libpng-dev libjpeg-dev libwebp-dev libsodium-dev" ;;
        zypper) echo "Hint: sudo zypper install libcurl-devel pkg-config libpng16-devel libjpeg-turbo-devel libwebp-devel libsodium-devel" ;;
        xbps)   echo "Hint: sudo xbps-install -S libcurl-devel pkg-config libpng-devel libjpeg-turbo-devel libwebp-devel libsodium-devel" ;;
        apk)    echo "Hint: sudo apk add curl-dev pkgconf libpng-dev libjpeg-turbo-dev libwebp-dev libsodium-dev" ;;
        *)      echo "Hint: install libcurl, pkg-config, libpng, libjpeg-turbo, libwebp, and libsodium development headers" ;;
      esac ;;
  esac
}

if ! command -v gcc >/dev/null 2>&1; then
  printf "  ✗ gcc not found in PATH\n" >&2
  printf "    %s\n" "$(hint_for dotz-discover)" >&2
  exit 1
fi

build() {
  local name="$1" out="$2" src="$3"
  shift 3
  if [[ $FORCE_REBUILD -eq 0 && -x "$out" && "$out" -nt "$src" ]]; then
    printf "  • up-to-date %s\n" "$name"
    return 0
  fi
  local err_log
  err_log="$(mktemp -t dotz-build-XXXXXX.log)"
  if gcc "${CFLAGS[@]}" -o "$out" "$src" "$@" 2>"$err_log"; then
    rm -f "$err_log"
    printf "  ✓ built %s\n" "$name"
  else
    printf "  ✗ failed %s\n" "$name" >&2
    sed 's/^/    /' "$err_log" >&2
    rm -f "$err_log"
    printf "    %s\n" "$(hint_for "$name")" >&2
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
  printf "    %s\n" "$(hint_for dotz-link)"
fi
