#!/usr/bin/env bash
# ==============================================================================
#  dotz — Clean Reversible Uninstaller & Backup Restorer
# ==============================================================================
set -euo pipefail

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

TARGET_SHELL="$XDG_CONFIG_HOME/quickshell/dotz"
DOTZ_CFG_DIR="$XDG_CONFIG_HOME/dotz"
DOTZ_DATA_DIR="$XDG_DATA_HOME/dotz"
DOTZ_CACHE_DIR="$XDG_CACHE_HOME/dotz"
BACKUP_ROOT="$XDG_DATA_HOME/dotz-backups"
HYPR_DIR="$XDG_CONFIG_HOME/hypr"
MANIFEST="$DOTZ_DATA_DIR/install-manifest.txt"

DRY_RUN=0
ASSUME_YES=0
PURGE_DATA=0
LIST_BACKUPS=0
RESTORE_DIR=""
NO_RESTORE=0

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_GOLD=$'\033[1;38;2;235;200;70m'
  C_BLUE=$'\033[1;38;2;72;128;255m'
  C_CYAN=$'\033[1;38;2;72;203;242m'
  C_RED=$'\033[1;38;2;235;75;75m'
  C_GREEN=$'\033[1;38;2;64;196;110m'
  C_DIM=$'\033[2m'
  C_BOLD=$'\033[1m'
  C_RST=$'\033[0m'
else
  C_GOLD=""; C_BLUE=""; C_CYAN=""; C_RED=""; C_GREEN=""; C_DIM=""; C_BOLD=""; C_RST=""
fi

usage() {
  cat <<EOF
${C_RED}dotz Uninstaller${C_RST} — Cleanly remove dotz and optionally restore backups

Usage: ./uninstall.sh [OPTIONS]

Options:
  --list-backups     List saved timestamped backups and exit
  --restore <path>   Restore files from a specific backup folder
  --no-restore       Do not restore backed-up files after uninstalling
  --purge-data       Also delete user data (notes, alarms, clipboard, config, AI venv)
  --dry-run          Preview every action without modifying any file
  -y, --yes          Skip confirmation prompts
  -h, --help         Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --list-backups) LIST_BACKUPS=1 ;;
    --no-restore)   NO_RESTORE=1 ;;
    --purge-data)   PURGE_DATA=1 ;;
    --dry-run)      DRY_RUN=1 ;;
    -y|--yes)       ASSUME_YES=1 ;;
    --restore)
      [[ $# -ge 2 ]] || { echo "Error: --restore requires a path" >&2; exit 1; }
      RESTORE_DIR="$2"; shift ;;
    -h|--help)      usage; exit 0 ;;
    *)              echo "Unknown option: $1 (try --help)" >&2; exit 1 ;;
  esac
  shift
done

ok()   { echo "  ${C_GREEN}✔${C_RST} $*"; }
warn() { echo "  ${C_GOLD}!${C_RST} $*"; }
info() { echo "  ${C_BLUE}•${C_RST} $*"; }

run() {
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "  ${C_DIM}[dry-run] $*${C_RST}"
  else
    "$@"
  fi
}

confirm() {
  local prompt="$1" default="${2:-n}"
  if [[ $ASSUME_YES -eq 1 ]]; then return 0; fi
  local hint="[y/N]"; [[ "$default" == "y" ]] && hint="[Y/n]"
  local ans=""
  read -r -p "  ${C_GOLD}?${C_RST} ${prompt} ${C_DIM}${hint}${C_RST} " ans || ans=""
  ans="${ans:-$default}"
  [[ "$ans" =~ ^[Yy] ]]
}

if [[ $LIST_BACKUPS -eq 1 ]]; then
  echo "${C_GOLD}Available dotz backups in $BACKUP_ROOT:${C_RST}"
  if [[ -d "$BACKUP_ROOT" ]]; then
    ls -1d "$BACKUP_ROOT"/* 2>/dev/null | sort -r || echo "  (none)"
  else
    echo "  (none)"
  fi
  exit 0
fi

echo ""
echo "${C_RED}  +==================================================================+${C_RST}"
echo "${C_RED}  |${C_GOLD}                dotz Uninstaller & Backup Restore                 ${C_RED}|${C_RST}"
echo "${C_RED}  +==================================================================+${C_RST}"
[[ $DRY_RUN -eq 1 ]] && echo "  ${C_GOLD}[DRY-RUN MODE]${C_RST} No files will be modified."
echo ""

if [[ $ASSUME_YES -eq 0 && $DRY_RUN -eq 0 ]]; then
  confirm "Remove dotz shell and Hyprland integration?" "y" || { info "Cancelled."; exit 0; }
fi

# 1) Stop running qs instance (skip on dry-run)
if [[ $DRY_RUN -eq 0 ]] && pgrep -x qs >/dev/null 2>&1; then
  pkill -x qs >/dev/null 2>&1 || true
  ok "Stopped running Quickshell (qs)"
fi

# 2) Strip fenced dotz blocks from Hyprland config files
strip_fenced_block() {
  local file="$1" marker="$2"
  [[ -f "$file" ]] || return 0
  grep -q "$marker" "$file" || return 0
  if [[ $DRY_RUN -eq 1 ]]; then
    info "[dry-run] strip fenced dotz block from $file"
    return 0
  fi
  python3 - "$file" << 'PY'
import re, sys
p = sys.argv[1]
txt = open(p).read()
cleaned = re.sub(r"\n*(?:--|#)\s*>>> dotz >>>[\s\S]*?(?:--|#)\s*<<< dotz <<<\n*", "\n", txt)
open(p, "w").write(cleaned.rstrip() + ("\n" if cleaned.strip() else ""))
PY
  ok "Removed dotz block from $file"
}

strip_fenced_block "$HYPR_DIR/hyprland.lua"  ">>> dotz >>>"
strip_fenced_block "$HYPR_DIR/hyprland.conf" ">>> dotz >>>"

for drop in "$HYPR_DIR/dotz.lua" "$HYPR_DIR/dotz.conf"; do
  if [[ -e "$drop" || -L "$drop" ]]; then
    run rm -f "$drop"
    ok "Removed $drop"
  fi
done

# 3) Remove installed dotz shell (symlink or copy)
if [[ -e "$TARGET_SHELL" || -L "$TARGET_SHELL" ]]; then
  run rm -rf "$TARGET_SHELL"
  ok "Removed $TARGET_SHELL"
else
  info "$TARGET_SHELL was not present"
fi

# 4) Resolve & optionally restore backup
MANIFEST_BACKUP=""
if [[ -f "$MANIFEST" ]]; then
  MANIFEST_BACKUP="$(grep '^backup_dir=' "$MANIFEST" | cut -d= -f2- || true)"
fi

if [[ $NO_RESTORE -eq 0 ]]; then
  PICK_BACKUP="$RESTORE_DIR"
  if [[ -z "$PICK_BACKUP" && -n "$MANIFEST_BACKUP" && -d "$MANIFEST_BACKUP" ]]; then
    PICK_BACKUP="$MANIFEST_BACKUP"
  fi
  if [[ -z "$PICK_BACKUP" && -d "$BACKUP_ROOT" ]]; then
    PICK_BACKUP="$(ls -1d "$BACKUP_ROOT"/* 2>/dev/null | sort -r | head -n1 || true)"
  fi

  if [[ -n "$PICK_BACKUP" && -d "$PICK_BACKUP" ]]; then
    if confirm "Restore previous files from $PICK_BACKUP?" "y"; then
      if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] restore files from $PICK_BACKUP -> $HOME/"
      else
        (
          cd "$PICK_BACKUP"
          find . \( -type f -o -type l \) | while read -r rel; do
            clean="${rel#./}"
            case "$clean" in
              */dotz.lua|*/dotz.conf) continue ;;
            esac
            dest="$HOME/$clean"
            mkdir -p "$(dirname "$dest")"
            cp -aP "$rel" "$dest"
          done
        )
        ok "Restored backup from $PICK_BACKUP"
      fi
    else
      info "Backup kept at $PICK_BACKUP"
    fi
  fi
fi

# 5) Optionally purge user data
if [[ $PURGE_DATA -eq 1 ]]; then
  for d in "$DOTZ_CFG_DIR" "$DOTZ_DATA_DIR" "$DOTZ_CACHE_DIR"; do
    if [[ -e "$d" ]]; then
      run rm -rf "$d"
      ok "Purged $d"
    fi
  done
else
  run rm -f "$MANIFEST"
  info "Preserved user data in $DOTZ_CFG_DIR and $DOTZ_DATA_DIR (use --purge-data to wipe)."
fi

echo ""
echo "  ${C_GREEN}✔${C_RST} ${C_BOLD}dotz uninstalled cleanly.${C_RST} Run ${C_CYAN}hyprctl reload${C_RST} to refresh Hyprland."
echo ""
