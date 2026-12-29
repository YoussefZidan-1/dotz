#!/usr/bin/env bash
# ==============================================================================
#  dotz — World-Class Zero-Breaking Installer, Updater, Doctor & Configurator
#  Pure Bash (zero gum/fzf/dialog/jq/bc deps) • 3 Render Tiers • Transactional
# ==============================================================================
set -Eeuo pipefail

# ---------- Bash version guard ----------
if [[ -z "${BASH_VERSINFO:-}" || "${BASH_VERSINFO[0]}" -lt 4 ]]; then
  echo "Error: dotz installer requires Bash 4.0 or newer (found: ${BASH_VERSION:-unknown})." >&2
  exit 1
fi

# ---------- Paths ----------
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_SHELL="$REPO_DIR/config/quickshell/dotz"

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

TARGET_SHELL="$XDG_CONFIG_HOME/quickshell/dotz"
DOTZ_CFG_DIR="$XDG_CONFIG_HOME/dotz"
DOTZ_DATA_DIR="$XDG_DATA_HOME/dotz"
DOTZ_CACHE_DIR="$XDG_CACHE_HOME/dotz"
DOTZ_STATE_DIR="$XDG_STATE_HOME/dotz"
BACKUP_ROOT="$XDG_DATA_HOME/dotz-backups"
HYPR_DIR="$XDG_CONFIG_HOME/hypr"
SYSTEMD_USER_DIR="$XDG_CONFIG_HOME/systemd/user"
SERVICE_FILE="$SYSTEMD_USER_DIR/dotz.service"
MANIFEST="$DOTZ_DATA_DIR/install-manifest.txt"
BOOT_GUARD="$DOTZ_STATE_DIR/boot-guard.json"
LOW_VRAM_FLAG="$DOTZ_CFG_DIR/low-vram"
DEPTH_VENV="$DOTZ_DATA_DIR/depth-venv"

# ---------- Runtime Defaults ----------
ACTION="install"      # install | update | repair | doctor | verify | export | import
STATE_FILE=""
MODE="link"           # link | copy
PROFILE="balanced"    # balanced | snappy | battery | eco | low-vram
INIT_SKIN=""
INIT_THEME=""
LOW_VRAM=0
HYPR_MODE="auto"      # auto | lua | conf | none
BINDS_PRESET="full"   # full | minimal | none
FORCE_BINDS=0
STARTUP_MODE="auto"   # auto | systemd | hyprland | manual
DEPS_SPEC="all"       # all | none | comma-separated packs
DO_REBUILD=0
DO_DEPTH_AI=0
DO_WIRE_APPS=0
DO_LAUNCH=0
DO_BACKUP=1
DRY_RUN=0
JSON_OUT=0
PLAIN_MODE=0
NO_COLOR_FLAG=0
ASCII_MODE=0
ALLOW_ROOT=0
ASSUME_YES=0

# Explicit-flag trackers (so wizard knows what was pinned via CLI)
CLI_MODE=0
CLI_PROFILE=0
CLI_SKIN=0
CLI_THEME=0
CLI_HYPR=0
CLI_BINDS=0
CLI_STARTUP=0
CLI_DEPS=0

# ---------- CLI Argument Parsing ----------
usage() {
  cat <<'EOF'
dotz Installer — Effortless, reversible, zero-breaking setup for dotz (Quickshell / Hyprland)

Usage: ./install.sh [MODE] [OPTIONS]

Modes:
  (default)                 Interactive TUI wizard (or linear CLI in non-TTY / --yes)
  --update                  Fast sync: rebuild changed C11 binaries, refresh perms/drop-in
  --repair                  Rebuild binaries, fix perms, reset boot-guard, verify configs
  --doctor                  Read-only deep health check (never modifies files)
  --verify                  Run dotz-discover / native / config verification gates
  --export-state <file>     Export user JSON settings & data (0600) via dotz-discover
  --import-state <file>     Restore user JSON settings & data via dotz-discover

Install Options:
  --link | --copy           Symlink (default, live git pull) or standalone copy
  --profile <name>          balanced | snappy | battery | eco | low-vram
  --skin <id>               Initial UI plugin id (validated against plugins/ui/)
  --theme <id>              Initial color theme id (validated against colors/)
  --low-vram                Enable ~/.config/dotz/low-vram (QSG_RENDER_LOOP=basic)
  --hypr-mode <mode>        auto | lua | conf | none
  --binds <preset>          full | minimal | none
  --force-binds             Emit dotz binds even if existing Hyprland config binds same key
  --no-hypr                 Alias for --hypr-mode none
  --systemd | --no-systemd  Enable or skip systemd user dotz.service
  --deps <packs|all|none>   Comma-separated: core,build,cc,media,capture,spot,py
  --skip-deps               Alias for --deps none
  --rebuild                 Force rebuilding all C11 binaries even if up to date
  --depth-ai                Install optional rembg AI cutout venv (~1.2 GB)
  --wire-apps               Opt-in non-destructive theme-engine wiring (backed up)
  --launch                  Launch/restart dotz after install and run startup health check
  --no-backup               Skip backup creation (advanced)

UX & Safety:
  --dry-run                 Full simulation — zero filesystem or process modifications
  --json                    Machine-readable JSON output for --doctor / --verify / --dry-run
  --plain                   Linear CLI output (no alternate screen / cursor control)
  --no-color                Disable ANSI colors
  --ascii                   Use pure ASCII borders instead of Unicode box-drawing
  --allow-root              Allow running as root (normally refused)
  -y, --yes                 Non-interactive mode (accept defaults automatically)
  -h, --help                Show this help message

Examples:
  ./install.sh
  ./install.sh --dry-run --yes --theme mania-enhanced --skin minecraft --profile eco --binds minimal --systemd
  ./install.sh --dry-run --json
  ./install.sh --doctor
  ./install.sh --update --launch
  ./install.sh --repair --rebuild
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --update)     ACTION="update" ;;
    --repair)     ACTION="repair" ;;
    --doctor)     ACTION="doctor" ;;
    --verify)     ACTION="verify" ;;
    --export-state)
      [[ $# -ge 2 ]] || { echo "Error: --export-state requires a file path" >&2; exit 1; }
      ACTION="export"; STATE_FILE="$2"; shift ;;
    --import-state)
      [[ $# -ge 2 ]] || { echo "Error: --import-state requires a file path" >&2; exit 1; }
      ACTION="import"; STATE_FILE="$2"; shift ;;
    --link)       MODE="link"; CLI_MODE=1 ;;
    --copy)       MODE="copy"; CLI_MODE=1 ;;
    --profile)
      [[ $# -ge 2 ]] || { echo "Error: --profile requires a value" >&2; exit 1; }
      PROFILE="$2"; CLI_PROFILE=1; shift ;;
    --skin)
      [[ $# -ge 2 ]] || { echo "Error: --skin requires a plugin id" >&2; exit 1; }
      INIT_SKIN="$2"; CLI_SKIN=1; shift ;;
    --theme)
      [[ $# -ge 2 ]] || { echo "Error: --theme requires a theme id" >&2; exit 1; }
      INIT_THEME="$2"; CLI_THEME=1; shift ;;
    --low-vram)   LOW_VRAM=1 ;;
    --hypr-mode)
      [[ $# -ge 2 ]] || { echo "Error: --hypr-mode requires auto|lua|conf|none" >&2; exit 1; }
      HYPR_MODE="$2"; CLI_HYPR=1; shift ;;
    --no-hypr)    HYPR_MODE="none"; CLI_HYPR=1 ;;
    --binds)
      [[ $# -ge 2 ]] || { echo "Error: --binds requires full|minimal|none" >&2; exit 1; }
      BINDS_PRESET="$2"; CLI_BINDS=1; shift ;;
    --force-binds) FORCE_BINDS=1 ;;
    --systemd)    STARTUP_MODE="systemd"; CLI_STARTUP=1 ;;
    --no-systemd) STARTUP_MODE="hyprland"; CLI_STARTUP=1 ;;
    --deps)
      [[ $# -ge 2 ]] || { echo "Error: --deps requires packs|all|none" >&2; exit 1; }
      DEPS_SPEC="$2"; CLI_DEPS=1; shift ;;
    --skip-deps)  DEPS_SPEC="none"; CLI_DEPS=1 ;;
    --rebuild)    DO_REBUILD=1 ;;
    --depth-ai)   DO_DEPTH_AI=1 ;;
    --wire-apps)  DO_WIRE_APPS=1 ;;
    --launch)     DO_LAUNCH=1 ;;
    --no-backup)  DO_BACKUP=0 ;;
    --dry-run)    DRY_RUN=1 ;;
    --json)       JSON_OUT=1 ;;
    --plain)      PLAIN_MODE=1 ;;
    --no-color)   NO_COLOR_FLAG=1 ;;
    --ascii)      ASCII_MODE=1 ;;
    --allow-root) ALLOW_ROOT=1 ;;
    -y|--yes)     ASSUME_YES=1 ;;
    -h|--help)    usage; exit 0 ;;
    *)
      echo "Unknown option: $1 (try --help)" >&2
      exit 1 ;;
  esac
  shift
done

# Normalize profile aliases
case "$PROFILE" in
  smooth)   PROFILE="balanced" ;;
  balanced|snappy|battery|eco) ;;
  low-vram) PROFILE="eco"; LOW_VRAM=1 ;;
  *)
    echo "Error: Unknown profile '$PROFILE'. Valid: balanced, snappy, battery, eco, low-vram" >&2
    exit 1 ;;
esac
[[ "$PROFILE" == "eco" ]] && LOW_VRAM=1

case "$HYPR_MODE" in
  auto|lua|conf|none) ;;
  *) echo "Error: Unknown --hypr-mode '$HYPR_MODE'. Valid: auto, lua, conf, none" >&2; exit 1 ;;
esac
case "$BINDS_PRESET" in
  full|minimal|none) ;;
  *) echo "Error: Unknown --binds preset '$BINDS_PRESET'. Valid: full, minimal, none" >&2; exit 1 ;;
esac

# ---------- Root safety guard ----------
if [[ $EUID -eq 0 && $ALLOW_ROOT -eq 0 ]]; then
  echo "Error: Refusing to run dotz installer as root (would chown ~/.config to root)." >&2
  echo "       Run as your normal user, or pass --allow-root if you really intend to." >&2
  exit 1
fi

# ---------- Sanity check source repo ----------
if [[ ! -d "$SRC_SHELL" || ! -f "$SRC_SHELL/shell.qml" ]]; then
  echo "Error: Could not find dotz shell at $SRC_SHELL" >&2
  exit 1
fi

# ---------- Terminal, Color & Box-Drawing Setup ----------
USE_TUI=0
if [[ -t 0 && -t 1 && $ASSUME_YES -eq 0 && $PLAIN_MODE -eq 0 && $DRY_RUN -eq 0 && $JSON_OUT -eq 0 ]]; then
  if [[ "$ACTION" == "install" ]]; then
    USE_TUI=1
  fi
fi

TERM_COLOR_TIER=0
if [[ -t 1 && -z "${NO_COLOR:-}" && $NO_COLOR_FLAG -eq 0 && $JSON_OUT -eq 0 ]]; then
  if [[ "${TERM:-}" == "linux" ]]; then
    TERM_COLOR_TIER=1
  else
    case "${COLORTERM:-}" in
      truecolor|24bit) TERM_COLOR_TIER=3 ;;
      *)
        case "${TERM:-}" in
          *256color*) TERM_COLOR_TIER=2 ;;
          dumb|"")   TERM_COLOR_TIER=0 ;;
          *)         TERM_COLOR_TIER=1 ;;
        esac ;;
    esac
  fi
fi

if [[ $TERM_COLOR_TIER -ge 3 ]]; then
  C_GOLD=$'\033[1;38;2;235;200;70m'
  C_BLUE=$'\033[1;38;2;72;128;255m'
  C_CYAN=$'\033[1;38;2;72;203;242m'
  C_RED=$'\033[1;38;2;235;75;75m'
  C_GREEN=$'\033[1;38;2;64;196;110m'
  C_MAG=$'\033[1;38;2;198;120;221m'
  C_BG_SEL=$'\033[48;2;32;48;96m'
  C_DIM=$'\033[2m'
  C_BOLD=$'\033[1m'
  C_INV=$'\033[7m'
  C_RST=$'\033[0m'
elif [[ $TERM_COLOR_TIER -eq 2 ]]; then
  C_GOLD=$'\033[1;38;5;221m'
  C_BLUE=$'\033[1;38;5;69m'
  C_CYAN=$'\033[1;38;5;81m'
  C_RED=$'\033[1;38;5;203m'
  C_GREEN=$'\033[1;38;5;77m'
  C_MAG=$'\033[1;38;5;176m'
  C_BG_SEL=$'\033[48;5;24m'
  C_DIM=$'\033[2m'
  C_BOLD=$'\033[1m'
  C_INV=$'\033[7m'
  C_RST=$'\033[0m'
elif [[ $TERM_COLOR_TIER -eq 1 ]]; then
  C_GOLD=$'\033[1;33m'
  C_BLUE=$'\033[1;34m'
  C_CYAN=$'\033[1;36m'
  C_RED=$'\033[1;31m'
  C_GREEN=$'\033[1;32m'
  C_MAG=$'\033[1;35m'
  C_BG_SEL=$'\033[7m'
  C_DIM=$'\033[2m'
  C_BOLD=$'\033[1m'
  C_INV=$'\033[7m'
  C_RST=$'\033[0m'
else
  C_GOLD=""; C_BLUE=""; C_CYAN=""; C_RED=""; C_GREEN=""; C_MAG=""
  C_BG_SEL=""; C_DIM=""; C_BOLD=""; C_INV=""; C_RST=""
fi

USE_UNICODE=1
if [[ $ASCII_MODE -eq 1 || "${TERM:-}" == "linux" || "${TERM:-}" == "dumb" ]]; then
  USE_UNICODE=0
else
  local_lc="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
  case "$local_lc" in
    *UTF-8*|*utf8*|*UTF8*|*utf-8*) USE_UNICODE=1 ;;
    "") USE_UNICODE=1 ;;
    *)  USE_UNICODE=0 ;;
  esac
fi

if [[ $USE_UNICODE -eq 1 ]]; then
  BX_TL="╭"; BX_TR="╮"; BX_BL="╰"; BX_BR="╯"; BX_H="─"; BX_V="│"
  BX_ML="├"; BX_MR="┤"
  ICO_OK="✔"; ICO_WARN="!"; ICO_ERR="✖"; ICO_INFO="•"; ICO_ASK="?"
  ICO_SEL="▸"; ICO_CHK_ON="◉"; ICO_CHK_OFF="○"; ICO_BAR_F="█"; ICO_BAR_E="░"
  SWATCH_CHR="▀▀"
  SPINNER_FRAMES=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
else
  BX_TL="+"; BX_TR="+"; BX_BL="+"; BX_BR="+"; BX_H="-"; BX_V="|"
  BX_ML="+"; BX_MR="+"
  ICO_OK="+"; ICO_WARN="!"; ICO_ERR="x"; ICO_INFO="*"; ICO_ASK="?"
  ICO_SEL=">"; ICO_CHK_ON="[x]"; ICO_CHK_OFF="[ ]"; ICO_BAR_F="#"; ICO_BAR_E="."
  SWATCH_CHR="##"
  SPINNER_FRAMES=('-' '\' '|' '/')
fi

term_cols() {
  local c=""
  c="$(tput cols 2>/dev/null || true)"
  [[ "$c" =~ ^[0-9]+$ && "$c" -ge 40 ]] && echo "$c" || echo 80
}
term_lines() {
  local l=""
  l="$(tput lines 2>/dev/null || true)"
  [[ "$l" =~ ^[0-9]+$ && "$l" -ge 15 ]] && echo "$l" || echo 24
}

# ---------- Transaction / Terminal Cleanup Trap ----------
IN_ALT_SCREEN=0
CURSOR_HIDDEN=0
SAVED_STTY=""
TX_ACTIVE=0
TX_BACKUP_TMP=""
TX_LOG_FILE=""
TX_UNDO=()
LOCK_FD=""

cleanup_terminal() {
  if [[ $CURSOR_HIDDEN -eq 1 ]]; then
    printf '\033[?25h' 2>/dev/null || true
    CURSOR_HIDDEN=0
  fi
  if [[ $IN_ALT_SCREEN -eq 1 ]]; then
    printf '\033[?1049l' 2>/dev/null || true
    IN_ALT_SCREEN=0
  fi
  if [[ -n "$SAVED_STTY" && -t 0 ]]; then
    stty "$SAVED_STTY" 2>/dev/null || true
    SAVED_STTY=""
  fi
}

tx_record_create() {
  # Path did not exist before this run; remove on rollback
  TX_UNDO+=("rm:$1")
}

tx_record_replace() {
  # Snapshot existing file/symlink into TX_BACKUP_TMP so rollback restores exact original
  local path="$1"
  [[ -n "$TX_BACKUP_TMP" && ( -e "$path" || -L "$path" ) ]] || { tx_record_create "$path"; return 0; }
  local idx="${#TX_UNDO[@]}"
  local snap="$TX_BACKUP_TMP/snap-$idx"
  if [[ -L "$path" ]]; then
    cp -P "$path" "$snap" 2>/dev/null || true
  else
    cp -a "$path" "$snap" 2>/dev/null || true
  fi
  TX_UNDO+=("restore:$path:$snap")
}

tx_rollback() {
  [[ ${#TX_UNDO[@]} -eq 0 ]] && return 0
  echo "" >&2
  echo "  ${C_RED}${ICO_ERR} Rolling back partial changes from failed install...${C_RST}" >&2
  local i entry kind p snap
  for (( i=${#TX_UNDO[@]}-1; i>=0; i-- )); do
    entry="${TX_UNDO[$i]}"
    kind="${entry%%:*}"
    if [[ "$kind" == "rm" ]]; then
      p="${entry#rm:}"
      rm -rf "$p" 2>/dev/null || true
    elif [[ "$kind" == "restore" ]]; then
      local rest="${entry#restore:}"
      p="${rest%%:*}"
      snap="${rest#*:}"
      rm -rf "$p" 2>/dev/null || true
      if [[ -e "$snap" || -L "$snap" ]]; then
        mkdir -p "$(dirname "$p")" 2>/dev/null || true
        cp -aP "$snap" "$p" 2>/dev/null || true
      fi
    fi
  done
  TX_UNDO=()
  echo "  ${C_GREEN}${ICO_OK} Partial changes rolled back cleanly.${C_RST}" >&2
  [[ -n "$TX_LOG_FILE" ]] && echo "  ${C_DIM}Full log: $TX_LOG_FILE${C_RST}" >&2
}

on_exit() {
  local rc=$?
  trap - EXIT INT TERM
  cleanup_terminal
  if [[ $rc -ne 0 && $TX_ACTIVE -eq 1 && $DRY_RUN -eq 0 ]]; then
    tx_rollback
  fi
  [[ -n "$TX_BACKUP_TMP" && -d "$TX_BACKUP_TMP" ]] && rm -rf "$TX_BACKUP_TMP" 2>/dev/null || true
  exit "$rc"
}

on_interrupt() {
  cleanup_terminal
  echo "" >&2
  echo "  ${C_GOLD}${ICO_WARN} Interrupted by user.${C_RST}" >&2
  exit 130
}

trap on_exit EXIT
trap on_interrupt INT TERM

acquire_lock() {
  [[ $DRY_RUN -eq 1 || "$ACTION" == "doctor" || "$ACTION" == "verify" ]] && return 0
  command -v flock >/dev/null 2>&1 || return 0
  local lock_file="${XDG_RUNTIME_DIR:-/tmp}/dotz-installer.lock"
  exec {LOCK_FD}>"$lock_file" || return 0
  if ! flock -n "$LOCK_FD"; then
    echo "Error: Another dotz installer/uninstaller instance is currently running ($lock_file)." >&2
    exit 1
  fi
}

# ---------- Logging & Small Helpers ----------
log_line() {
  [[ -n "$TX_LOG_FILE" && $DRY_RUN -eq 0 ]] || return 0
  printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >> "$TX_LOG_FILE" 2>/dev/null || true
}

init_log_file() {
  [[ $DRY_RUN -eq 1 || "$ACTION" == "doctor" || "$ACTION" == "verify" ]] && return 0
  mkdir -p "$DOTZ_STATE_DIR" 2>/dev/null || return 0
  chmod 0700 "$DOTZ_STATE_DIR" 2>/dev/null || true
  TX_LOG_FILE="$DOTZ_STATE_DIR/install-$(date +%Y-%m-%d_%H%M%S).log"
  : > "$TX_LOG_FILE"
  chmod 0600 "$TX_LOG_FILE" 2>/dev/null || true
  log_line "dotz install.sh started (action=$ACTION, mode=$MODE, profile=$PROFILE)"
}

ok()   { [[ $JSON_OUT -eq 1 ]] && return 0; echo "  ${C_GREEN}${ICO_OK}${C_RST} $*"; log_line "OK: $*"; }
warn() { [[ $JSON_OUT -eq 1 ]] && return 0; echo "  ${C_GOLD}${ICO_WARN}${C_RST} $*"; log_line "WARN: $*"; }
info() { [[ $JSON_OUT -eq 1 ]] && return 0; echo "  ${C_BLUE}${ICO_INFO}${C_RST} $*"; log_line "INFO: $*"; }
fail() { [[ $JSON_OUT -eq 1 ]] && return 0; echo "  ${C_RED}${ICO_ERR}${C_RST} $*" >&2; log_line "ERR: $*"; }

json_esc() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

run_cmd() {
  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] $*${C_RST}"
    return 0
  fi
  log_line "RUN: $*"
  "$@"
}

repeat_ch() {
  local ch="$1" count="$2" out="" i
  for ((i = 0; i < count; i++)); do out+="$ch"; done
  printf '%s' "$out"
}

# Track whether user completed interactive wizard (enables launch toggle & review)
WIZARD_RAN=0
# Per-bind override list (from interactive conflict resolver)
OVERRIDE_BINDS=()
# Opt-in competing daemons to stop cleanly
STOP_CONFLICTS=()
# Rolling log state
SPINNER_WIDTH=64

# ANSI-aware pure-Bash width helpers (single-width chars -> exact right borders!)
strip_ansi() {
  local s="$1"
  local esc=$'\033'
  # Remove CSI sequences \033[...m / \033[...K / \033[...H / \033[...J
  while [[ "$s" == *"${esc}["* ]]; do
    local before="${s%%"${esc}["*}"
    local rest="${s#*"${esc}["}"
    local trimmed=""
    if [[ "$rest" =~ ^[0-9\;]*[A-Za-z](.*)$ ]]; then
      trimmed="${BASH_REMATCH[1]}"
    else
      break
    fi
    s="${before}${trimmed}"
  done
  printf '%s' "$s"
}

vis_len() {
  local plain
  plain="$(strip_ansi "$1")"
  printf '%d' "${#plain}"
}

pad_vis() {
  # pad_vis <text> <target_width>
  local txt="$1" target="$2" len pad
  len="$(vis_len "$txt")"
  pad=$(( target - len ))
  printf '%s' "$txt"
  if (( pad > 0 )); then
    repeat_ch " " "$pad"
  fi
}

trunc_plain() {
  local txt="$1" max="$2"
  if (( ${#txt} > max && max > 3 )); then
    printf '%s...' "${txt:0:$((max - 3))}"
  elif (( ${#txt} > max )); then
    printf '%s' "${txt:0:max}"
  else
    printf '%s' "$txt"
  fi
}

box_top() {
  local w="$1" col="${2:-$C_BLUE}"
  printf '  %s%s%s%s%s\n' "$col" "$BX_TL" "$(repeat_ch "$BX_H" "$((w - 2))")" "$BX_TR" "$C_RST"
}
box_mid() {
  local w="$1" col="${2:-$C_BLUE}"
  printf '  %s%s%s%s%s\n' "$col" "$BX_ML" "$(repeat_ch "$BX_H" "$((w - 2))")" "$BX_MR" "$C_RST"
}
box_bot() {
  local w="$1" col="${2:-$C_BLUE}"
  printf '  %s%s%s%s%s\n' "$col" "$BX_BL" "$(repeat_ch "$BX_H" "$((w - 2))")" "$BX_BR" "$C_RST"
}
box_line() {
  local w="$1" text="$2" col="${3:-$C_BLUE}"
  local inner=$(( w - 4 ))
  local plain
  plain="$(strip_ansi "$text")"
  local vlen="${#plain}"
  # If plain text overflows box, safely truncate unstyled to keep border razor sharp
  if (( vlen > inner )); then
    text="$(trunc_plain "$plain" "$inner")"
    vlen="$(vis_len "$text")"
  fi
  local pad=$(( inner - vlen ))
  (( pad < 0 )) && pad=0
  printf '  %s%s%s %s%s%s %s%s%s\n' \
    "$col" "$BX_V" "$C_RST" "$text" "$C_RST" "$(repeat_ch " " "$pad")" "$col" "$BX_V" "$C_RST"
}

box_title_line() {
  local w="$1" title="$2" col="${3:-$C_BLUE}"
  local inner=$(( w - 4 ))
  local tlen
  tlen="$(vis_len "$title")"
  local left=$(( (inner - tlen) / 2 ))
  (( left < 0 )) && left=0
  local right=$(( inner - tlen - left ))
  (( right < 0 )) && right=0
  printf '  %s%s%s %s%s%s%s %s%s%s\n' \
    "$col" "$BX_V" "$C_RST" "$(repeat_ch " " "$left")" "$title" "$C_RST" "$(repeat_ch " " "$right")" "$col" "$BX_V" "$C_RST"
}

print_banner() {
  [[ $JSON_OUT -eq 1 ]] && return 0
  local cols w
  cols="$(term_cols)"
  w=72
  (( cols - 4 < w )) && w=$(( cols - 4 ))
  echo ""
  box_top "$w"
  if [[ $w -ge 66 && $USE_UNICODE -eq 1 ]]; then
    box_line "$w" "  ${C_GOLD}██████╗   ██████╗  ████████╗ ███████╗${C_RST}   ${C_CYAN}SONIC MANIA SHELL${C_RST}"
    box_line "$w" "  ${C_GOLD}██╔══██╗ ██╔═══██╗ ╚══██╔══╝ ╚══███╔╝${C_RST}   ${C_DIM}Quickshell • Qt 6${C_RST}"
    box_line "$w" "  ${C_GOLD}██║  ██║ ██║   ██║    ██║      ███╔╝${C_RST}    ${C_GREEN}${#THEME_IDS[@]} Themes • ${#SKIN_IDS[@]} Skins${C_RST}"
    box_line "$w" "  ${C_GOLD}██████╔╝ ╚██████╔╝    ██║     ███████╗${C_RST}  ${C_MAG}Native C11 Helpers${C_RST}"
  else
    box_line "$w" "  ${C_GOLD}DOTZ${C_RST}  ${C_CYAN}Quickshell Desktop Shell${C_RST}  (${#THEME_IDS[@]} themes, ${#SKIN_IDS[@]} skins)"
  fi
  box_bot "$w"
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "  ${C_GOLD}[DRY-RUN]${C_RST} Full simulation — zero files, processes, or packages will be modified."
  fi
  echo ""
}

section_hdr() {
  [[ $JSON_OUT -eq 1 ]] && return 0
  local num="$1" total="$2" title="$3"
  local bw=20 filled=$(( num * 20 / total )) empty
  empty=$(( bw - filled ))
  local bar
  bar="$(repeat_ch "$ICO_BAR_F" "$filled")$(repeat_ch "$ICO_BAR_E" "$empty")"
  echo ""
  echo "${C_CYAN}[${bar}]${C_RST} ${C_GOLD}ACT ${num}/${total}${C_RST} ${C_BOLD}${title}${C_RST}"
}

confirm_prompt() {
  local prompt="$1" default="${2:-y}"
  if [[ $ASSUME_YES -eq 1 ]]; then
    [[ "$default" == "y" ]]
    return $?
  fi
  local hint="[Y/n]"
  [[ "$default" == "n" ]] && hint="[y/N]"
  local ans=""
  read -r -p "  ${C_GOLD}${ICO_ASK}${C_RST} ${prompt} ${C_DIM}${hint}${C_RST} " ans || ans=""
  ans="${ans:-$default}"
  [[ "$ans" =~ ^[Yy] ]]
}

# ---------- Dynamic Theme & UI Plugin Discovery ----------
THEME_IDS=()
THEME_NAMES=()
THEME_KINDS=()
THEME_DESCS=()
THEME_SWATCH_BG=()
THEME_SWATCH_SURF=()
THEME_SWATCH_BORDER=()
THEME_SWATCH_ACCENT=()
THEME_SWATCH_SEC=()
THEME_SWATCH_TEXT=()
THEME_SWATCH_DIM=()
THEME_SWATCH_OK=()
THEME_SWATCH_DANGER=()

SKIN_IDS=()
SKIN_NAMES=()
SKIN_DESCS=()
SKIN_BARPOS=()
SKIN_STATUS=()
SKIN_REC_THEME=()
SKIN_PREV_BG=()
SKIN_PREV_SURF=()
SKIN_PREV_ACCENT=()
SKIN_PREV_GOLD=()
SKIN_PREV_TEXT=()

discover_themes() {
  THEME_IDS=(); THEME_NAMES=(); THEME_KINDS=(); THEME_DESCS=()
  THEME_SWATCH_BG=(); THEME_SWATCH_SURF=(); THEME_SWATCH_BORDER=()
  THEME_SWATCH_ACCENT=(); THEME_SWATCH_SEC=(); THEME_SWATCH_TEXT=()
  THEME_SWATCH_DIM=(); THEME_SWATCH_OK=(); THEME_SWATCH_DANGER=()
  local cdir="$SRC_SHELL/colors"
  [[ -d "$cdir" ]] || return 0
  if command -v python3 >/dev/null 2>&1; then
    while IFS=$'\t' read -r tid tname tkind tdesc sbg ssurf sbord sacc ssec stxt sdim sok sdng; do
      [[ -n "$tid" ]] || continue
      THEME_IDS+=("$tid")
      THEME_NAMES+=("$tname")
      THEME_KINDS+=("$tkind")
      THEME_DESCS+=("$tdesc")
      THEME_SWATCH_BG+=("$sbg")
      THEME_SWATCH_SURF+=("$ssurf")
      THEME_SWATCH_BORDER+=("$sbord")
      THEME_SWATCH_ACCENT+=("$sacc")
      THEME_SWATCH_SEC+=("$ssec")
      THEME_SWATCH_TEXT+=("$stxt")
      THEME_SWATCH_DIM+=("$sdim")
      THEME_SWATCH_OK+=("$sok")
      THEME_SWATCH_DANGER+=("$sdng")
    done < <(python3 - "$cdir" <<'PY'
import glob, json, os, sys
cdir = sys.argv[1]
for p in sorted(glob.glob(os.path.join(cdir, "*.json"))):
    tid = os.path.splitext(os.path.basename(p))[0]
    try:
        d = json.load(open(p, encoding="utf-8"))
    except Exception:
        continue
    if not isinstance(d, dict):
        continue
    cols = d.get("colors") if isinstance(d.get("colors"), dict) else {}
    def clean(v):
        return str(v or "").replace("\t", " ").replace("\n", " ").strip()
    print("\t".join([
        clean(d.get("id") or tid),
        clean(d.get("name") or tid),
        clean(d.get("kind") or "dark").upper(),
        clean(d.get("description") or ""),
        clean(cols.get("bg") or "#161D3A"),
        clean(cols.get("surface") or "#111730"),
        clean(cols.get("border") or "#283766"),
        clean(cols.get("accent") or "#2149C9"),
        clean(cols.get("secondary") or "#EBC846"),
        clean(cols.get("text") or cols.get("textOnBg") or "#E8EEF8"),
        clean(cols.get("textDim") or "#7A8CB2"),
        clean(cols.get("success") or "#28AD5C"),
        clean(cols.get("danger") or "#D93E32"),
    ]))
PY
)
  else
    local f tid
    for f in "$cdir"/*.json; do
      [[ -f "$f" ]] || continue
      tid="$(basename "$f" .json)"
      THEME_IDS+=("$tid"); THEME_NAMES+=("$tid"); THEME_KINDS+=("DARK"); THEME_DESCS+=("")
      THEME_SWATCH_BG+=("#161D3A"); THEME_SWATCH_SURF+=("#111730"); THEME_SWATCH_BORDER+=("#283766")
      THEME_SWATCH_ACCENT+=("#2149C9"); THEME_SWATCH_SEC+=("#EBC846"); THEME_SWATCH_TEXT+=("#E8EEF8")
      THEME_SWATCH_DIM+=("#7A8CB2"); THEME_SWATCH_OK+=("#28AD5C"); THEME_SWATCH_DANGER+=("#D93E32")
    done
  fi
}

discover_skins() {
  SKIN_IDS=(); SKIN_NAMES=(); SKIN_DESCS=(); SKIN_BARPOS=(); SKIN_STATUS=(); SKIN_REC_THEME=()
  SKIN_PREV_BG=(); SKIN_PREV_SURF=(); SKIN_PREV_ACCENT=(); SKIN_PREV_GOLD=(); SKIN_PREV_TEXT=()
  local pdir="$SRC_SHELL/plugins/ui"
  [[ -d "$pdir" ]] || return 0
  if command -v python3 >/dev/null 2>&1; then
    while IFS=$'\t' read -r sid sname sdesc sbar sstat srec pbg psurf pacc pgold ptxt; do
      [[ -n "$sid" ]] || continue
      SKIN_IDS+=("$sid")
      SKIN_NAMES+=("$sname")
      SKIN_DESCS+=("$sdesc")
      SKIN_BARPOS+=("$sbar")
      SKIN_STATUS+=("$sstat")
      SKIN_REC_THEME+=("$srec")
      SKIN_PREV_BG+=("$pbg")
      SKIN_PREV_SURF+=("$psurf")
      SKIN_PREV_ACCENT+=("$pacc")
      SKIN_PREV_GOLD+=("$pgold")
      SKIN_PREV_TEXT+=("$ptxt")
    done < <(python3 - "$pdir" <<'PY'
import glob, json, os, sys
pdir = sys.argv[1]
for m in sorted(glob.glob(os.path.join(pdir, "*", "manifest.json"))):
    sid = os.path.basename(os.path.dirname(m))
    try:
        d = json.load(open(m, encoding="utf-8"))
    except Exception:
        continue
    prev = d.get("preview") if isinstance(d.get("preview"), dict) else {}
    def clean(v):
        return str(v or "").replace("\t", " ").replace("\n", " ").strip()
    print("\t".join([
        clean(d.get("id") or sid),
        clean(d.get("name") or sid),
        clean(d.get("description") or ""),
        clean(d.get("barPosition") or "top"),
        clean(d.get("status") or "stable"),
        clean(d.get("recommendedColorTheme") or ""),
        clean(prev.get("bg") or "#161D3A"),
        clean(prev.get("surface") or "#111730"),
        clean(prev.get("accent") or "#2149C9"),
        clean(prev.get("gold") or "#EBC846"),
        clean(prev.get("text") or "#E8EEF8"),
    ]))
PY
)
  else
    local m sid
    for m in "$pdir"/*/manifest.json; do
      [[ -f "$m" ]] || continue
      sid="$(basename "$(dirname "$m")")"
      SKIN_IDS+=("$sid"); SKIN_NAMES+=("$sid"); SKIN_DESCS+=(""); SKIN_BARPOS+=("top")
      SKIN_STATUS+=("stable"); SKIN_REC_THEME+=("")
      SKIN_PREV_BG+=("#161D3A"); SKIN_PREV_SURF+=("#111730"); SKIN_PREV_ACCENT+=("#2149C9")
      SKIN_PREV_GOLD+=("#EBC846"); SKIN_PREV_TEXT+=("#E8EEF8")
    done
  fi
}

ansi_fg_hex() {
  local hex="${1#\#}"
  [[ $TERM_COLOR_TIER -ge 3 && "$hex" =~ ^[0-9A-Fa-f]{6}$ ]] || return 0
  printf '\033[38;2;%d;%d;%dm' "$((16#${hex:0:2}))" "$((16#${hex:2:2}))" "$((16#${hex:4:2}))"
}

ansi_bg_hex() {
  local hex="${1#\#}"
  [[ $TERM_COLOR_TIER -ge 3 && "$hex" =~ ^[0-9A-Fa-f]{6}$ ]] || return 0
  printf '\033[48;2;%d;%d;%dm' "$((16#${hex:0:2}))" "$((16#${hex:2:2}))" "$((16#${hex:4:2}))"
}

hex_swatch() {
  local hex="${1#\#}"
  [[ $TERM_COLOR_TIER -ge 3 && "$hex" =~ ^[0-9A-Fa-f]{6}$ ]] || { printf '%s' "$SWATCH_CHR"; return 0; }
  printf '\033[48;2;%d;%d;%dm  \033[0m' "$((16#${hex:0:2}))" "$((16#${hex:2:2}))" "$((16#${hex:4:2}))"
}

skin_exists() {
  local needle="$1" s
  for s in "${SKIN_IDS[@]}"; do [[ "$s" == "$needle" ]] && return 0; done
  return 1
}

theme_exists() {
  local needle="$1" t
  for t in "${THEME_IDS[@]}"; do [[ "$t" == "$needle" ]] && return 0; done
  return 1
}

skin_rec_theme() {
  local needle="$1" i
  for ((i = 0; i < ${#SKIN_IDS[@]}; i++)); do
    if [[ "${SKIN_IDS[$i]}" == "$needle" ]]; then
      printf '%s' "${SKIN_REC_THEME[$i]}"
      return 0
    fi
  done
}

# Validate CLI skin/theme right after discovery
discover_themes
discover_skins

if [[ -n "$INIT_THEME" ]] && ! theme_exists "$INIT_THEME"; then
  echo "Error: Unknown theme '$INIT_THEME'. Available themes (${#THEME_IDS[@]}):" >&2
  printf '  - %s\n' "${THEME_IDS[@]}" >&2
  exit 1
fi
if [[ -n "$INIT_SKIN" ]] && ! skin_exists "$INIT_SKIN"; then
  echo "Error: Unknown UI skin '$INIT_SKIN'. Available skins (${#SKIN_IDS[@]}):" >&2
  printf '  - %s\n' "${SKIN_IDS[@]}" >&2
  exit 1
fi

# ---------- Pre-Flight Read-Only System Probe ----------
SYS_DISTRO="Unknown Linux"
SYS_ID="unknown"
SYS_ID_LIKE=""
SYS_KERNEL="$(uname -r 2>/dev/null || echo unknown)"
SYS_ARCH="$(uname -m 2>/dev/null || echo unknown)"
SYS_IMMUTABLE=0
SYS_IMMUTABLE_REASON=""
SYS_PKG_MGR="unknown"
SYS_AUR_HELPER=""
SYS_CPU="unknown"
SYS_CORES=1
SYS_RAM_MB=0
SYS_RAM_AVAIL_MB=0
SYS_GPU="unknown"
SYS_VRAM_MB=0
RECOMMEND_ECO=0
SYS_SESSION="${XDG_SESSION_TYPE:-unknown}"
SYS_WAYLAND="${WAYLAND_DISPLAY:-}"
SYS_HYPR_VER=""
SYS_HYPR_MAJOR=0
SYS_HYPR_MINOR=0
SYS_HYPR_MODERN=1
SYS_HYPR_DETECTED_MODE="none"
SYS_QS_VER=""
SYS_QT_ABI_WARN=""
SYS_PAM_SVC=""
SYS_DISK_FREE_MB=0
SYS_WRITABLE_OK=1
SYS_WRITABLE_ERRS=()
EXISTING_INSTALL=0
EXISTING_MODE=""
EXISTING_REPO=""
EXISTING_BACKUP=""
EXISTING_GIT_REV=""
EXISTING_GIT_DIRTY=0
EXISTING_BOOT_FAILS=0
EXISTING_SERVICE=0
RUNNING_CONFLICTS=()
BIND_CONFLICTS=()

probe_system() {
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    SYS_DISTRO="${PRETTY_NAME:-${NAME:-Linux}}"
    SYS_ID="${ID:-unknown}"
    SYS_ID_LIKE="${ID_LIKE:-}"
  fi

  # Immutable / declarative detection
  if [[ -e /etc/NIXOS ]]; then
    SYS_IMMUTABLE=1; SYS_IMMUTABLE_REASON="NixOS (declarative)"
  elif command -v rpm-ostree >/dev/null 2>&1 && [[ -d /ostree ]]; then
    SYS_IMMUTABLE=1; SYS_IMMUTABLE_REASON="rpm-ostree immutable image"
  elif [[ ! -w /usr && -e /run/ostree-booted ]]; then
    SYS_IMMUTABLE=1; SYS_IMMUTABLE_REASON="read-only ostree /usr"
  fi

  # Package manager + AUR helper
  if command -v pacman >/dev/null 2>&1; then SYS_PKG_MGR="pacman"
  elif command -v dnf >/dev/null 2>&1; then SYS_PKG_MGR="dnf"
  elif command -v apt-get >/dev/null 2>&1; then SYS_PKG_MGR="apt"
  elif command -v zypper >/dev/null 2>&1; then SYS_PKG_MGR="zypper"
  elif command -v xbps-install >/dev/null 2>&1; then SYS_PKG_MGR="xbps"
  elif command -v apk >/dev/null 2>&1; then SYS_PKG_MGR="apk"
  elif command -v nix >/dev/null 2>&1; then SYS_PKG_MGR="nix"
  else SYS_PKG_MGR="unknown"
  fi
  if [[ "$SYS_PKG_MGR" == "pacman" ]]; then
    if command -v paru >/dev/null 2>&1; then SYS_AUR_HELPER="paru"
    elif command -v yay >/dev/null 2>&1; then SYS_AUR_HELPER="yay"
    fi
  fi

  # CPU & RAM
  SYS_CORES="$(nproc 2>/dev/null || echo 1)"
  if [[ -r /proc/cpuinfo ]]; then
    SYS_CPU="$(awk -F: '/^model name/{sub(/^ +/,"",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null || echo unknown)"
  fi
  if [[ -r /proc/meminfo ]]; then
    local mem_kb avail_kb
    mem_kb="$(awk '/^MemTotal:/{print $2; exit}' /proc/meminfo 2>/dev/null || echo 0)"
    avail_kb="$(awk '/^MemAvailable:/{print $2; exit}' /proc/meminfo 2>/dev/null || echo 0)"
    SYS_RAM_MB=$(( ${mem_kb:-0} / 1024 ))
    SYS_RAM_AVAIL_MB=$(( ${avail_kb:-0} / 1024 ))
  fi

  # GPU & VRAM (sysfs first, zero root needed; lspci fallback for name)
  if command -v lspci >/dev/null 2>&1; then
    SYS_GPU="$(lspci 2>/dev/null | awk -F': ' '/VGA|3D|Display/{print $2; exit}' | sed 's/ (rev .*//' || echo unknown)"
  fi
  local vram_file
  for vram_file in /sys/class/drm/card*/device/mem_info_vram_total; do
    [[ -r "$vram_file" ]] || continue
    local vb
    vb="$(cat "$vram_file" 2>/dev/null || echo 0)"
    if [[ "$vb" =~ ^[0-9]+$ && "$vb" -gt 0 ]]; then
      local vmb=$(( vb / 1024 / 1024 ))
      (( vmb > SYS_VRAM_MB )) && SYS_VRAM_MB=$vmb
    fi
  done
  if [[ $SYS_VRAM_MB -eq 0 ]] && command -v nvidia-smi >/dev/null 2>&1; then
    local nv
    nv="$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | head -n1 || echo 0)"
    [[ "$nv" =~ ^[0-9]+$ ]] && SYS_VRAM_MB=$nv
  fi

  if [[ ( $SYS_RAM_MB -gt 0 && $SYS_RAM_MB -le 6144 ) || ( $SYS_VRAM_MB -gt 0 && $SYS_VRAM_MB -le 512 ) ]]; then
    RECOMMEND_ECO=1
  fi

  # Hyprland version & config mode
  local hv_raw=""
  if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    hv_raw="$(hyprctl version 2>/dev/null | head -n1 || true)"
  fi
  if [[ -z "$hv_raw" ]] && command -v Hyprland >/dev/null 2>&1; then
    hv_raw="$(Hyprland --version 2>/dev/null | head -n1 || true)"
  fi
  if [[ "$hv_raw" =~ ([0-9]+)\.([0-9]+)(\.([0-9]+))? ]]; then
    SYS_HYPR_MAJOR="${BASH_REMATCH[1]}"
    SYS_HYPR_MINOR="${BASH_REMATCH[2]}"
    SYS_HYPR_VER="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}${BASH_REMATCH[3]:-}"
    if [[ $SYS_HYPR_MAJOR -eq 0 && $SYS_HYPR_MINOR -lt 45 ]]; then
      SYS_HYPR_MODERN=0
    fi
  fi
  if [[ -f "$HYPR_DIR/hyprland.lua" ]]; then SYS_HYPR_DETECTED_MODE="lua"
  elif [[ -f "$HYPR_DIR/hyprland.conf" ]]; then SYS_HYPR_DETECTED_MODE="conf"
  else SYS_HYPR_DETECTED_MODE="none"
  fi

  # Quickshell & Qt ABI mismatch detection
  if command -v qs >/dev/null 2>&1; then
    SYS_QS_VER="$(qs --version 2>/dev/null | head -n1 || true)"
    local qs_log=""
    for f in "/run/user/${UID:-$(id -u)}/quickshell/by-id/"*/log.log; do
      [[ -r "$f" ]] || continue
      if [[ -z "$qs_log" || "$f" -nt "$qs_log" ]]; then qs_log="$f"; fi
    done
    if [[ -n "$qs_log" ]]; then
      SYS_QT_ABI_WARN="$(grep -i 'built against qt' "$qs_log" 2>/dev/null | head -n1 | sed 's/^.*WARN[^:]*: *//' || true)"
    fi
  fi

  # PAM check via repo helper
  if [[ -x "$SRC_SHELL/scripts/check-pam.sh" ]]; then
    SYS_PAM_SVC="$("$SRC_SHELL/scripts/check-pam.sh" 2>/dev/null || echo login)"
  else
    SYS_PAM_SVC="login"
  fi

  # Disk free space & writable XDG dirs
  local check_path="$XDG_DATA_HOME"
  while [[ ! -e "$check_path" && "$check_path" != "/" ]]; do check_path="$(dirname "$check_path")"; done
  SYS_DISK_FREE_MB="$(df -Pm "$check_path" 2>/dev/null | awk 'NR>1{val=$(NF-2)} END{print val+0}' || echo 0)"
  [[ "$SYS_DISK_FREE_MB" =~ ^[0-9]+$ ]] || SYS_DISK_FREE_MB=0
  SYS_WRITABLE_OK=1
  SYS_WRITABLE_ERRS=()
  local xd
  for xd in "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"; do
    local p="$xd"
    while [[ ! -e "$p" && "$p" != "/" ]]; do p="$(dirname "$p")"; done
    if [[ ! -w "$p" ]]; then
      SYS_WRITABLE_OK=0
      SYS_WRITABLE_ERRS+=("$xd (via $p)")
    fi
  done

  # Existing install & git state
  if [[ -L "$TARGET_SHELL" && "$(readlink -f "$TARGET_SHELL" 2>/dev/null || true)" == "$(readlink -f "$SRC_SHELL")" ]]; then
    EXISTING_INSTALL=1; EXISTING_MODE="link"
  elif [[ -f "$MANIFEST" ]]; then
    EXISTING_INSTALL=1
    EXISTING_MODE="$(grep '^mode=' "$MANIFEST" | cut -d= -f2- || echo copy)"
  elif [[ -d "$TARGET_SHELL" && -f "$TARGET_SHELL/shell.qml" ]]; then
    EXISTING_INSTALL=1; EXISTING_MODE="copy"
  fi
  if [[ -f "$MANIFEST" ]]; then
    EXISTING_REPO="$(grep '^repo_dir=' "$MANIFEST" | cut -d= -f2- || true)"
    EXISTING_BACKUP="$(grep '^backup_dir=' "$MANIFEST" | cut -d= -f2- || true)"
  fi
  if [[ -d "$REPO_DIR/.git" ]] && command -v git >/dev/null 2>&1; then
    EXISTING_GIT_REV="$(git -C "$REPO_DIR" rev-parse --short HEAD 2>/dev/null || true)"
    EXISTING_GIT_DIRTY="$(git -C "$REPO_DIR" status --porcelain 2>/dev/null | wc -l | tr -d ' ' || echo 0)"
  fi
  if [[ -r "$BOOT_GUARD" ]]; then
    EXISTING_BOOT_FAILS="$(grep -oE '"failures"[[:space:]]*:[[:space:]]*[0-9]+' "$BOOT_GUARD" 2>/dev/null | grep -oE '[0-9]+' | head -n1 || echo 0)"
  fi
  if [[ -f "$SERVICE_FILE" ]]; then
    EXISTING_SERVICE=1
    if [[ $EXISTING_INSTALL -eq 0 ]] && grep -qF "$SRC_SHELL" "$SERVICE_FILE" 2>/dev/null; then
      EXISTING_INSTALL=1; EXISTING_MODE="service"
    fi
  fi

  # Running competing shells/daemons
  RUNNING_CONFLICTS=()
  local proc
  for proc in waybar swaync dunst mako ags hyprpaper swww-daemon awww-daemon cliphist nm-applet; do
    if pgrep -x "$proc" >/dev/null 2>&1; then
      RUNNING_CONFLICTS+=("$proc")
    fi
  done
}

# Scoped dotz process detection (NEVER matches other qs configs!)
dotz_running_pids() {
  local p cmd target_real src_real
  target_real="$(readlink -f "$TARGET_SHELL" 2>/dev/null || echo "$TARGET_SHELL")"
  src_real="$(readlink -f "$SRC_SHELL" 2>/dev/null || echo "$SRC_SHELL")"
  for p in $(pgrep -x qs 2>/dev/null || true) $(pgrep -x quickshell 2>/dev/null || true); do
    [[ "$p" =~ ^[0-9]+$ ]] || continue
    cmd="$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null || true)"
    if [[ "$cmd" == *"quickshell/dotz"* || "$cmd" == *"$target_real"* || "$cmd" == *"$src_real"* ]]; then
      echo "$p"
    fi
  done
}

stop_dotz_processes() {
  local pids=() p
  while read -r p; do [[ -n "$p" ]] && pids+=("$p"); done < <(dotz_running_pids | sort -u)
  if [[ ${#pids[@]} -gt 0 ]]; then
    for p in "${pids[@]}"; do
      kill "$p" 2>/dev/null || true
    done
    sleep 0.25
    for p in "${pids[@]}"; do
      kill -0 "$p" 2>/dev/null && kill -9 "$p" 2>/dev/null || true
    done
  fi
  # Clean strictly dotz-owned orphan helpers
  for p in $(pgrep -x wl-paste 2>/dev/null || true); do
    tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -qF '__DOTZ_CLIP__' && kill "$p" 2>/dev/null || true
  done
  for p in $(pgrep -x cava 2>/dev/null || true); do
    if [[ "$(awk '/^PPid:/{print $2}' "/proc/$p/status" 2>/dev/null || true)" == "1" ]]; then
      tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -qF 'dotz-cava.conf' && kill "$p" 2>/dev/null || true
    fi
  done
  for p in $(pgrep -x taskmgr-probe 2>/dev/null || true); do
    [[ "$(awk '/^PPid:/{print $2}' "/proc/$p/status" 2>/dev/null || true)" == "1" ]] && kill "$p" 2>/dev/null || true
  done
}

# ---------- Keybind Preset & Conflict Scanner ----------
# Each entry: "key_combo|shortcut_name|flags|desc"
get_preset_binds() {
  local preset="$1"
  local list=()
  case "$preset" in
    none) return 0 ;;
    minimal)
      list=(
        "SUPER + A|dotz:toggleLauncher||Smart Spotlight Launcher"
        "SUPER + V|dotz:toggleClipboard||Clipboard & Vault Studio"
        "SUPER + L|dotz:lock||Lock Screen"
        "CTRL + SHIFT + Escape|dotz:toggleTaskManager||Task Manager"
        "XF86PowerOff|dotz:togglePower|locked|Power Menu"
        "SUPER + SHIFT + E|dotz:toggleEditMode||Depth Widget Edit Mode"
      ) ;;
    full)
      list=(
        "SUPER + A|dotz:toggleLauncher||Smart Spotlight Launcher"
        "SUPER + D|dotz:toggleDashboard||Expanding Hub Dashboard"
        "SUPER + N|dotz:toggleNotifications||Notification Center"
        "SUPER + O|dotz:toggleControlCenter||Control Center"
        "SUPER + M|dotz:toggleMedia||Media Popup"
        "SUPER + comma|dotz:toggleSettings||Settings Window"
        "SUPER + V|dotz:toggleClipboard||Clipboard & Vault Studio"
        "SUPER + SHIFT + V|dotz:toggleFavorites||Pinned Clipboard / Vault"
        "SUPER + semicolon|dotz:toggleEmoji||Emoji Picker"
        "SUPER + ALT + K|dotz:toggleKaomoji||Kaomoji Picker"
        "SUPER + equal|dotz:toggleCalc||Calculator Tape"
        "SUPER + SHIFT + P|dotz:toggleCommands||Command Palette"
        "SUPER + SHIFT + W|dotz:toggleWallpaperPicker||Wallpaper Picker"
        "SUPER + SHIFT + T|dotz:toggleThemePicker||Theme Picker"
        "SUPER + SHIFT + E|dotz:toggleEditMode||Depth Widget Edit Mode"
        "SUPER + SHIFT + D|dotz:toggleDepth||Toggle Depth Wallpaper"
        "SUPER + L|dotz:lock||Lock Screen"
        "CTRL + SHIFT + Escape|dotz:toggleTaskManager||Task Manager"
        "CTRL + ALT + DELETE|dotz:togglePower||Power Menu"
        "XF86PowerOff|dotz:togglePower|locked|Power Menu"
        "SUPER + Escape|dotz:closePanel||Close Active Overlay"
        "Print|dotz:captureRegion||Screenshot Region"
        "SHIFT + Print|dotz:captureScreen||Screenshot Full Screen"
        "ALT + Print|dotz:captureWindow||Screenshot Active Window"
        "SUPER + SHIFT + R|dotz:toggleRecording||Toggle Screen Recording"
        "XF86AudioMicMute|dotz:toggleMicMute|locked|Toggle Mic Mute"
      ) ;;
  esac
  printf '%s\n' "${list[@]}"
}

norm_bind_key() {
  # Normalize "SUPER + SHIFT + V" / "SUPER SHIFT, V" -> sorted lowercase mods + ":" + lowercase key
  local raw="$1"
  raw="${raw//MOD/SUPER}"
  raw="${raw// /}"
  raw="${raw//\"/}"
  raw="${raw//\'/}"
  raw="${raw//../}"
  local parts=()
  IFS='+,' read -ra parts <<< "$raw"
  local mods=() key="" tok low
  for tok in "${parts[@]}"; do
    [[ -n "$tok" ]] || continue
    low="$(printf '%s' "$tok" | tr '[:upper:]' '[:lower:]')"
    case "$low" in
      super|mainmod|logo|win) mods+=("super") ;;
      ctrl|control)           mods+=("ctrl") ;;
      shift)                  mods+=("shift") ;;
      alt|meta)               mods+=("alt") ;;
      *)                      key="$low" ;;
    esac
  done
  local sorted=""
  if [[ ${#mods[@]} -gt 0 ]]; then
    sorted="$(printf '%s\n' "${mods[@]}" | sort -u | paste -sd+ -)"
  fi
  printf '%s:%s' "$sorted" "$key"
}

scan_bind_conflicts() {
  local preset="$1"
  BIND_CONFLICTS=()
  [[ "$preset" == "none" ]] && return 0
  [[ -d "$HYPR_DIR" ]] || return 0
  local existing_keys=""
  # Collect binds from user's Hyprland files, excluding dotz.lua/dotz.conf and fenced blocks
  if command -v python3 >/dev/null 2>&1; then
    existing_keys="$(python3 - "$HYPR_DIR" <<'PY'
import glob, os, re, sys
hdir = sys.argv[1]
found = set()
def norm(s):
    s = s.replace("MOD", "SUPER").replace("..", "").replace('"', "").replace("'", "")
    toks = [t.strip().lower() for t in re.split(r"[+,]", s) if t.strip()]
    mods, key = [], ""
    for t in toks:
        if t in ("super", "mainmod", "logo", "win", "$mainmod"): mods.append("super")
        elif t in ("ctrl", "control"): mods.append("ctrl")
        elif t == "shift": mods.append("shift")
        elif t in ("alt", "meta"): mods.append("alt")
        else: key = t
    return "+".join(sorted(set(mods))) + ":" + key

for ext in ("*.lua", "*.conf"):
    for p in glob.glob(os.path.join(hdir, ext)):
        bn = os.path.basename(p)
        if bn in ("dotz.lua", "dotz.conf"):
            continue
        try:
            txt = open(p, encoding="utf-8", errors="ignore").read()
        except Exception:
            continue
        txt = re.sub(r"(?:--|#)\s*>>> dotz >>>[\s\S]*?(?:--|#)\s*<<< dotz <<<", "", txt)
        if p.endswith(".lua"):
            for m in re.finditer(r'hl\.bind\s*\(\s*([^,]+),', txt):
                found.add(norm(m.group(1)))
        else:
            for m in re.finditer(r'^\s*bind[lerm]*\s*=\s*([^,]+),\s*([^,]+),', txt, re.M):
                found.add(norm(m.group(1) + "," + m.group(2)))
for k in sorted(found):
    print(k)
PY
)"
  fi
  [[ -n "$existing_keys" ]] || return 0
  local entry key sc fl desc nk
  while IFS= read -r entry; do
    [[ -n "$entry" ]] || continue
    IFS='|' read -r key sc fl desc <<< "$entry"
    nk="$(norm_bind_key "$key")"
    if grep -Fxq "$nk" <<< "$existing_keys"; then
      BIND_CONFLICTS+=("$key ($sc)")
    fi
  done < <(get_preset_binds "$preset")
}

# ---------- Distro Package Matrix ----------
# Packs: core, build, cc, media, capture, spot, py
pack_label() {
  case "$1" in
    core)    echo "Core (Hyprland, Quickshell, wl-clipboard, PipeWire, systemd)" ;;
    build)   echo "Native C11 Build Toolchain (gcc, pkg-config, sodium, png/jpeg/webp, curl)" ;;
    cc)      echo "Control Center & Hardware (NM, BlueZ, rfkill, brightness, hyprsunset, power)" ;;
    media)   echo "Media, Fonts & Previews (cava, playerctl, JetBrainsMono Nerd, rsvg, unzip)" ;;
    capture) echo "Screenshots & Recording (grim, slurp, jq, gpu-screen-recorder)" ;;
    spot)    echo "Spotlight & Clipboard Tools (fd, wtype, tesseract, qrencode)" ;;
    py)      echo "Python Fallbacks (python3, Pillow, NumPy)" ;;
  esac
}

pack_ids() {
  case "$1" in
    core)    echo "hyprland quickshell wl-clipboard pipewire" ;;
    build)   echo "gcc pkgconfig libsodium libpng libjpeg libwebp libcurl" ;;
    cc)      echo "networkmanager bluez rfkill brightnessctl hyprsunset power-profiles-daemon" ;;
    media)   echo "cava playerctl nerd-font librsvg unzip" ;;
    capture) echo "grim slurp jq gpu-screen-recorder" ;;
    spot)    echo "fd wtype tesseract tesseract-eng qrencode" ;;
    py)      echo "python3 python-pillow python-numpy" ;;
  esac
}

id_installed() {
  local id="$1"
  case "$id" in
    hyprland)      command -v hyprland >/dev/null 2>&1 || command -v Hyprland >/dev/null 2>&1 ;;
    quickshell)    command -v qs >/dev/null 2>&1 || command -v quickshell >/dev/null 2>&1 ;;
    wl-clipboard)  command -v wl-copy >/dev/null 2>&1 && command -v wl-paste >/dev/null 2>&1 ;;
    pipewire)      command -v pw-play >/dev/null 2>&1 || command -v wpctl >/dev/null 2>&1 ;;
    gcc)           command -v gcc >/dev/null 2>&1 ;;
    pkgconfig)     command -v pkg-config >/dev/null 2>&1 ;;
    libsodium)     pkg-config --exists libsodium 2>/dev/null || [[ -f /usr/include/sodium.h ]] ;;
    libpng)        pkg-config --exists libpng 2>/dev/null || [[ -f /usr/include/png.h ]] ;;
    libjpeg)       pkg-config --exists libjpeg 2>/dev/null || [[ -f /usr/include/jpeglib.h ]] ;;
    libwebp)       pkg-config --exists libwebp 2>/dev/null || [[ -f /usr/include/webp/decode.h ]] ;;
    libcurl)       pkg-config --exists libcurl 2>/dev/null ;;
    networkmanager) command -v nmcli >/dev/null 2>&1 ;;
    bluez)         command -v bluetoothctl >/dev/null 2>&1 ;;
    rfkill)        command -v rfkill >/dev/null 2>&1 ;;
    brightnessctl) command -v brightnessctl >/dev/null 2>&1 ;;
    hyprsunset)    command -v hyprsunset >/dev/null 2>&1 ;;
    power-profiles-daemon) command -v powerprofilesctl >/dev/null 2>&1 ;;
    cava)          command -v cava >/dev/null 2>&1 ;;
    playerctl)     command -v playerctl >/dev/null 2>&1 ;;
    nerd-font)     command -v fc-list >/dev/null 2>&1 && fc-list 2>/dev/null | grep -qiE "JetBrains ?Mono Nerd Font" ;;
    librsvg)       command -v rsvg-convert >/dev/null 2>&1 || [[ -f /usr/lib/libsvg-2.so || -f /usr/lib/librsvg-2.so ]] ;;
    unzip)         command -v unzip >/dev/null 2>&1 ;;
    grim)          command -v grim >/dev/null 2>&1 ;;
    slurp)         command -v slurp >/dev/null 2>&1 ;;
    jq)            command -v jq >/dev/null 2>&1 ;;
    gpu-screen-recorder) command -v gpu-screen-recorder >/dev/null 2>&1 ;;
    fd)            command -v fd >/dev/null 2>&1 || command -v fdfind >/dev/null 2>&1 ;;
    wtype)         command -v wtype >/dev/null 2>&1 ;;
    tesseract)     command -v tesseract >/dev/null 2>&1 ;;
    tesseract-eng) command -v tesseract >/dev/null 2>&1 && tesseract --list-langs 2>/dev/null | grep -qx "eng" ;;
    qrencode)      command -v qrencode >/dev/null 2>&1 ;;
    python3)       command -v python3 >/dev/null 2>&1 ;;
    python-pillow) command -v python3 >/dev/null 2>&1 && python3 -c "import PIL" >/dev/null 2>&1 ;;
    python-numpy)  command -v python3 >/dev/null 2>&1 && python3 -c "import numpy" >/dev/null 2>&1 ;;
    *)             return 1 ;;
  esac
}

map_pkg() {
  local mgr="$1" id="$2"
  case "$mgr:$id" in
    pacman:hyprland)              echo "hyprland" ;;
    pacman:quickshell)            echo "quickshell" ;;
    pacman:wl-clipboard)          echo "wl-clipboard" ;;
    pacman:pipewire)              echo "pipewire" ;;
    pacman:gcc)                   echo "gcc" ;;
    pacman:pkgconfig)             echo "pkgconf" ;;
    pacman:libsodium)             echo "libsodium" ;;
    pacman:libpng)                echo "libpng" ;;
    pacman:libjpeg)               echo "libjpeg-turbo" ;;
    pacman:libwebp)               echo "libwebp" ;;
    pacman:libcurl)               echo "curl" ;;
    pacman:networkmanager)        echo "networkmanager" ;;
    pacman:bluez)                 echo "bluez-utils" ;;
    pacman:rfkill)                echo "util-linux" ;;
    pacman:brightnessctl)         echo "brightnessctl" ;;
    pacman:hyprsunset)            echo "hyprsunset" ;;
    pacman:power-profiles-daemon) echo "power-profiles-daemon" ;;
    pacman:cava)                  echo "cava" ;;
    pacman:playerctl)             echo "playerctl" ;;
    pacman:nerd-font)             echo "ttf-jetbrains-mono-nerd" ;;
    pacman:librsvg)               echo "librsvg" ;;
    pacman:unzip)                 echo "unzip" ;;
    pacman:grim)                  echo "grim" ;;
    pacman:slurp)                 echo "slurp" ;;
    pacman:jq)                    echo "jq" ;;
    pacman:gpu-screen-recorder)   echo "gpu-screen-recorder" ;;
    pacman:fd)                    echo "fd" ;;
    pacman:wtype)                 echo "wtype" ;;
    pacman:tesseract)             echo "tesseract" ;;
    pacman:tesseract-eng)         echo "tesseract-data-eng" ;;
    pacman:qrencode)              echo "qrencode" ;;
    pacman:python3)               echo "python" ;;
    pacman:python-pillow)         echo "python-pillow" ;;
    pacman:python-numpy)          echo "python-numpy" ;;

    dnf:hyprland)                 echo "hyprland" ;;
    dnf:quickshell)               echo "quickshell" ;;
    dnf:wl-clipboard)             echo "wl-clipboard" ;;
    dnf:pipewire)                 echo "pipewire-utils" ;;
    dnf:gcc)                      echo "gcc" ;;
    dnf:pkgconfig)                echo "pkgconf-pkg-config" ;;
    dnf:libsodium)                echo "libsodium-devel" ;;
    dnf:libpng)                   echo "libpng-devel" ;;
    dnf:libjpeg)                  echo "libjpeg-turbo-devel" ;;
    dnf:libwebp)                  echo "libwebp-devel" ;;
    dnf:libcurl)                  echo "libcurl-devel" ;;
    dnf:networkmanager)           echo "NetworkManager" ;;
    dnf:bluez)                    echo "bluez" ;;
    dnf:rfkill)                   echo "util-linux" ;;
    dnf:brightnessctl)            echo "brightnessctl" ;;
    dnf:hyprsunset)               echo "hyprsunset" ;;
    dnf:power-profiles-daemon)    echo "power-profiles-daemon" ;;
    dnf:cava)                     echo "cava" ;;
    dnf:playerctl)                echo "playerctl" ;;
    dnf:nerd-font)                echo "" ;;
    dnf:librsvg)                  echo "librsvg2-tools" ;;
    dnf:unzip)                    echo "unzip" ;;
    dnf:grim)                     echo "grim" ;;
    dnf:slurp)                    echo "slurp" ;;
    dnf:jq)                       echo "jq" ;;
    dnf:gpu-screen-recorder)      echo "gpu-screen-recorder" ;;
    dnf:fd)                       echo "fd-find" ;;
    dnf:wtype)                    echo "wtype" ;;
    dnf:tesseract)                echo "tesseract" ;;
    dnf:tesseract-eng)            echo "tesseract-langpack-eng" ;;
    dnf:qrencode)                 echo "qrencode" ;;
    dnf:python3)                  echo "python3" ;;
    dnf:python-pillow)            echo "python3-pillow" ;;
    dnf:python-numpy)             echo "python3-numpy" ;;

    apt:hyprland)                 echo "hyprland" ;;
    apt:quickshell)               echo "" ;;
    apt:wl-clipboard)             echo "wl-clipboard" ;;
    apt:pipewire)                 echo "pipewire-bin" ;;
    apt:gcc)                      echo "gcc" ;;
    apt:pkgconfig)                echo "pkg-config" ;;
    apt:libsodium)                echo "libsodium-dev" ;;
    apt:libpng)                   echo "libpng-dev" ;;
    apt:libjpeg)                  echo "libjpeg-dev" ;;
    apt:libwebp)                  echo "libwebp-dev" ;;
    apt:libcurl)                  echo "libcurl4-openssl-dev" ;;
    apt:networkmanager)           echo "network-manager" ;;
    apt:bluez)                    echo "bluez" ;;
    apt:rfkill)                   echo "rfkill" ;;
    apt:brightnessctl)            echo "brightnessctl" ;;
    apt:hyprsunset)               echo "" ;;
    apt:power-profiles-daemon)    echo "power-profiles-daemon" ;;
    apt:cava)                     echo "cava" ;;
    apt:playerctl)                echo "playerctl" ;;
    apt:nerd-font)                echo "" ;;
    apt:librsvg)                  echo "librsvg2-bin" ;;
    apt:unzip)                    echo "unzip" ;;
    apt:grim)                     echo "grim" ;;
    apt:slurp)                    echo "slurp" ;;
    apt:jq)                       echo "jq" ;;
    apt:gpu-screen-recorder)      echo "" ;;
    apt:fd)                       echo "fd-find" ;;
    apt:wtype)                    echo "wtype" ;;
    apt:tesseract)                echo "tesseract-ocr" ;;
    apt:tesseract-eng)            echo "tesseract-ocr-eng" ;;
    apt:qrencode)                 echo "qrencode" ;;
    apt:python3)                  echo "python3" ;;
    apt:python-pillow)            echo "python3-pil" ;;
    apt:python-numpy)             echo "python3-numpy" ;;

    zypper:hyprland)              echo "hyprland" ;;
    zypper:quickshell)            echo "quickshell" ;;
    zypper:wl-clipboard)          echo "wl-clipboard" ;;
    zypper:pipewire)              echo "pipewire-tools" ;;
    zypper:gcc)                   echo "gcc" ;;
    zypper:pkgconfig)             echo "pkg-config" ;;
    zypper:libsodium)             echo "libsodium-devel" ;;
    zypper:libpng)                echo "libpng16-devel" ;;
    zypper:libjpeg)               echo "libjpeg-turbo-devel" ;;
    zypper:libwebp)               echo "libwebp-devel" ;;
    zypper:libcurl)               echo "libcurl-devel" ;;
    zypper:networkmanager)        echo "NetworkManager" ;;
    zypper:bluez)                 echo "bluez" ;;
    zypper:rfkill)                echo "util-linux" ;;
    zypper:brightnessctl)         echo "brightnessctl" ;;
    zypper:hyprsunset)            echo "hyprsunset" ;;
    zypper:power-profiles-daemon) echo "power-profiles-daemon" ;;
    zypper:cava)                  echo "cava" ;;
    zypper:playerctl)             echo "playerctl" ;;
    zypper:nerd-font)             echo "" ;;
    zypper:librsvg)               echo "rsvg-convert" ;;
    zypper:unzip)                 echo "unzip" ;;
    zypper:grim)                  echo "grim" ;;
    zypper:slurp)                 echo "slurp" ;;
    zypper:jq)                    echo "jq" ;;
    zypper:gpu-screen-recorder)   echo "" ;;
    zypper:fd)                    echo "fd" ;;
    zypper:wtype)                 echo "wtype" ;;
    zypper:tesseract)             echo "tesseract-ocr" ;;
    zypper:tesseract-eng)         echo "tesseract-ocr-traineddata-english" ;;
    zypper:qrencode)              echo "qrencode" ;;
    zypper:python3)               echo "python3" ;;
    zypper:python-pillow)         echo "python3-Pillow" ;;
    zypper:python-numpy)          echo "python3-numpy" ;;

    xbps:hyprland)                echo "hyprland" ;;
    xbps:quickshell)              echo "quickshell" ;;
    xbps:wl-clipboard)            echo "wl-clipboard" ;;
    xbps:pipewire)                echo "pipewire" ;;
    xbps:gcc)                     echo "gcc" ;;
    xbps:pkgconfig)               echo "pkg-config" ;;
    xbps:libsodium)               echo "libsodium-devel" ;;
    xbps:libpng)                  echo "libpng-devel" ;;
    xbps:libjpeg)                 echo "libjpeg-turbo-devel" ;;
    xbps:libwebp)                 echo "libwebp-devel" ;;
    xbps:libcurl)                 echo "libcurl-devel" ;;
    xbps:networkmanager)          echo "NetworkManager" ;;
    xbps:bluez)                   echo "bluez" ;;
    xbps:rfkill)                  echo "util-linux" ;;
    xbps:brightnessctl)           echo "brightnessctl" ;;
    xbps:hyprsunset)              echo "hyprsunset" ;;
    xbps:power-profiles-daemon)   echo "power-profiles-daemon" ;;
    xbps:cava)                    echo "cava" ;;
    xbps:playerctl)               echo "playerctl" ;;
    xbps:nerd-font)               echo "nerd-fonts-symbols-ttf" ;;
    xbps:librsvg)                 echo "librsvg-utils" ;;
    xbps:unzip)                   echo "unzip" ;;
    xbps:grim)                    echo "grim" ;;
    xbps:slurp)                   echo "slurp" ;;
    xbps:jq)                      echo "jq" ;;
    xbps:gpu-screen-recorder)     echo "" ;;
    xbps:fd)                      echo "fd" ;;
    xbps:wtype)                   echo "wtype" ;;
    xbps:tesseract)               echo "tesseract-ocr" ;;
    xbps:tesseract-eng)           echo "tesseract-ocr-eng" ;;
    xbps:qrencode)                echo "qrencode" ;;
    xbps:python3)                 echo "python3" ;;
    xbps:python-pillow)           echo "python3-Pillow" ;;
    xbps:python-numpy)            echo "python3-numpy" ;;

    apk:hyprland)                 echo "hyprland" ;;
    apk:quickshell)               echo "quickshell" ;;
    apk:wl-clipboard)             echo "wl-clipboard" ;;
    apk:pipewire)                 echo "pipewire-tools" ;;
    apk:gcc)                      echo "gcc" ;;
    apk:pkgconfig)                echo "pkgconf" ;;
    apk:libsodium)                echo "libsodium-dev" ;;
    apk:libpng)                   echo "libpng-dev" ;;
    apk:libjpeg)                  echo "libjpeg-turbo-dev" ;;
    apk:libwebp)                  echo "libwebp-dev" ;;
    apk:libcurl)                  echo "curl-dev" ;;
    apk:networkmanager)           echo "networkmanager" ;;
    apk:bluez)                    echo "bluez" ;;
    apk:rfkill)                   echo "rfkill" ;;
    apk:brightnessctl)            echo "brightnessctl" ;;
    apk:hyprsunset)               echo "hyprsunset" ;;
    apk:power-profiles-daemon)    echo "power-profiles-daemon" ;;
    apk:cava)                     echo "cava" ;;
    apk:playerctl)                echo "playerctl" ;;
    apk:nerd-font)                echo "" ;;
    apk:librsvg)                  echo "librsvg" ;;
    apk:unzip)                    echo "unzip" ;;
    apk:grim)                     echo "grim" ;;
    apk:slurp)                    echo "slurp" ;;
    apk:jq)                       echo "jq" ;;
    apk:gpu-screen-recorder)      echo "" ;;
    apk:fd)                       echo "fd" ;;
    apk:wtype)                    echo "wtype" ;;
    apk:tesseract)                echo "tesseract-ocr" ;;
    apk:tesseract-eng)            echo "tesseract-ocr-data-eng" ;;
    apk:qrencode)                 echo "qrencode" ;;
    apk:python3)                  echo "python3" ;;
    apk:python-pillow)            echo "py3-pillow" ;;
    apk:python-numpy)             echo "py3-numpy" ;;
    *)                            echo "" ;;
  esac
}

SELECTED_PACKS=(core build cc media capture spot py)
MISSING_IDS=()

collect_missing_deps() {
  MISSING_IDS=()
  local pack id
  for pack in "${SELECTED_PACKS[@]}"; do
    for id in $(pack_ids "$pack"); do
      if ! id_installed "$id"; then
        MISSING_IDS+=("$id")
      fi
    done
  done
}

resolve_packs_from_spec() {
  local spec="$1"
  SELECTED_PACKS=()
  case "$spec" in
    none) SELECTED_PACKS=() ;;
    all)  SELECTED_PACKS=(core build cc media capture spot py) ;;
    *)
      local p
      IFS=',' read -ra _p <<< "$spec"
      for p in "${_p[@]}"; do
        case "$p" in
          core|build|cc|media|capture|spot|py) SELECTED_PACKS+=("$p") ;;
          *) warn "Ignoring unknown dep pack '$p'" ;;
        esac
      done ;;
  esac
}

# ---------- Pre-Flight Dashboard Rendering ----------
render_preflight() {
  local cols w
  cols="$(term_cols)"
  w=74
  (( cols - 4 < w )) && w=$(( cols - 4 ))
  box_top "$w"
  box_line "$w" "${C_GOLD}PRE-FLIGHT SYSTEM DASHBOARD${C_RST}"
  box_mid "$w"
  box_line "$w" "${C_BOLD}System:${C_RST}    $SYS_DISTRO  ${C_DIM}(${SYS_KERNEL} • ${SYS_ARCH})${C_RST}"
  local pm_str="$SYS_PKG_MGR"
  [[ -n "$SYS_AUR_HELPER" ]] && pm_str+=" + ${SYS_AUR_HELPER}"
  [[ $SYS_IMMUTABLE -eq 1 ]] && pm_str+=" ${C_GOLD}[${SYS_IMMUTABLE_REASON}]${C_RST}"
  box_line "$w" "${C_BOLD}Packages:${C_RST}  $pm_str"
  box_line "$w" "${C_BOLD}CPU/RAM:${C_RST}   $SYS_CPU (${SYS_CORES}T) • ${SYS_RAM_MB} MB RAM (${SYS_RAM_AVAIL_MB} MB free)"
  local gpu_str="$SYS_GPU"
  [[ $SYS_VRAM_MB -gt 0 ]] && gpu_str+=" (${SYS_VRAM_MB} MB VRAM)"
  box_line "$w" "${C_BOLD}GPU:${C_RST}       $gpu_str"
  if [[ $RECOMMEND_ECO -eq 1 ]]; then
    box_line "$w" "${C_GOLD}${ICO_WARN} Hint:${C_RST}     Low RAM/VRAM detected — consider ${C_CYAN}--profile eco${C_RST} (QSG_RENDER_LOOP=basic)"
  fi
  local hypr_str="${SYS_HYPR_VER:-not detected} (config: ${SYS_HYPR_DETECTED_MODE})"
  box_line "$w" "${C_BOLD}Desktop:${C_RST}   ${SYS_SESSION} (${SYS_WAYLAND:-no wayland}) • Hyprland ${hypr_str}"
  box_line "$w" "${C_BOLD}Shell:${C_RST}     ${SYS_QS_VER:-quickshell missing} • PAM: ${SYS_PAM_SVC}"
  if [[ -n "$SYS_QT_ABI_WARN" ]]; then
    box_line "$w" "${C_GOLD}${ICO_WARN} Qt ABI:${C_RST}   ${C_DIM}${SYS_QT_ABI_WARN}${C_RST}"
  fi
  local disk_color="$C_GREEN"
  if [[ "$SYS_DISK_FREE_MB" -lt 250 || ( $DO_DEPTH_AI -eq 1 && "$SYS_DISK_FREE_MB" -lt 2048 ) ]]; then
    disk_color="$C_GOLD"
  fi
  local wr_str="${C_GREEN}all writable${C_RST}"
  [[ $SYS_WRITABLE_OK -eq 0 ]] && wr_str="${C_RED}not writable: ${SYS_WRITABLE_ERRS[*]}${C_RST}"
  box_line "$w" "${C_BOLD}Storage:${C_RST}   ${disk_color}${SYS_DISK_FREE_MB} MB free${C_RST} • XDG dirs: ${wr_str}"
  if [[ $EXISTING_INSTALL -eq 1 ]]; then
    local ex_str="mode=${EXISTING_MODE}"
    [[ -n "$EXISTING_GIT_REV" ]] && ex_str+=" • git=${EXISTING_GIT_REV}"
    [[ "$EXISTING_GIT_DIRTY" -gt 0 ]] && ex_str+=" (${EXISTING_GIT_DIRTY} dirty)"
    [[ $EXISTING_SERVICE -eq 1 ]] && ex_str+=" • dotz.service"
    [[ "$EXISTING_BOOT_FAILS" -gt 0 ]] && ex_str+=" • ${C_RED}boot-guard failures=${EXISTING_BOOT_FAILS}${C_RST}"
    box_line "$w" "${C_BOLD}Existing:${C_RST}  ${C_CYAN}${ex_str}${C_RST}"
    [[ -n "$EXISTING_BACKUP" ]] && box_line "$w" "${C_BOLD}Backup:${C_RST}    ${C_DIM}${EXISTING_BACKUP}${C_RST}"
  fi
  if [[ ${#RUNNING_CONFLICTS[@]} -gt 0 ]]; then
    box_line "$w" "${C_GOLD}Conflicts:${C_RST} Running: ${RUNNING_CONFLICTS[*]} ${C_DIM}(not disabled automatically)${C_RST}"
  fi
  if [[ ${#BIND_CONFLICTS[@]} -gt 0 ]]; then
    box_line "$w" "${C_GOLD}Keybinds:${C_RST}  ${#BIND_CONFLICTS[@]} collision(s) vs existing Hyprland config"
  fi
  box_bot "$w"
  echo ""
}

# ---------- Pure-Bash Flicker-Free Interactive TUI Engine ----------
tui_enter() {
  [[ $IN_ALT_SCREEN -eq 1 ]] && return 0
  SAVED_STTY="$(stty -g 2>/dev/null || true)"
  printf '\033[?1049h\033[?25l\033[2J\033[H'
  IN_ALT_SCREEN=1
  CURSOR_HIDDEN=1
}

tui_leave() {
  cleanup_terminal
}

read_key() {
  local k="" k2="" k3=""
  IFS= read -rsn1 k 2>/dev/null || { echo "EOF"; return 0; }
  if [[ -z "$k" ]]; then echo "ENTER"; return 0; fi
  if [[ "$k" == $'\x1b' ]]; then
    IFS= read -rsn1 -t 0.05 k2 2>/dev/null || { echo "ESC"; return 0; }
    if [[ "$k2" == "[" ]]; then
      IFS= read -rsn1 -t 0.05 k3 2>/dev/null || { echo "ESC"; return 0; }
      case "$k3" in
        A) echo "UP" ;;
        B) echo "DOWN" ;;
        C) echo "RIGHT" ;;
        D) echo "LEFT" ;;
        5) IFS= read -rsn1 -t 0.05 _ 2>/dev/null || true; echo "PGUP" ;;
        6) IFS= read -rsn1 -t 0.05 _ 2>/dev/null || true; echo "PGDN" ;;
        *) echo "OTHER" ;;
      esac
    else
      echo "ESC"
    fi
    return 0
  fi
  case "$k" in
    " ") echo "SPACE" ;;
    k)   echo "UP" ;;
    j)   echo "DOWN" ;;
    q|Q) echo "QUIT" ;;
    b|B) echo "BACK" ;;
    a|A) echo "ALL" ;;
    n|N) echo "NONE" ;;
    w|W) echo "WIRE" ;;
    l|L) echo "LAUNCH" ;;
    "?") echo "HELP" ;;
    *)   echo "CHAR:$k" ;;
  esac
}

# Atomic flicker-free frame emitter (DEC Synchronized Output + per-line erase)
tui_flush_frame() {
  local raw="$1"
  local max_lines out="" ln count=0
  max_lines="$(term_lines)"
  # Strip trailing blank line and clamp strictly to terminal height to prevent scroll flicker!
  while IFS= read -r ln; do
    count=$(( count + 1 ))
    (( count >= max_lines )) && break
    out+="${ln}"$'\033[K\n'
  done <<< "$raw"
  # Begin sync update (?2026h), home, paint clamped frame, clear leftover bottom, end sync (?2026l)
  printf '\033[?2026h\033[H%s\033[J\033[?2026l' "$out"
}

# Friendly first-time Welcome screen ("saw a screenshot, never read the README")
tui_welcome_screen() {
  local cols w key frame
  local dep_note=""
  if [[ ${#MISSING_IDS[@]} -eq 0 ]]; then
    dep_note="${C_GREEN}${ICO_OK} All packages ready — you can launch right away!${C_RST}"
  else
    dep_note="${C_GOLD}${ICO_INFO} ${#MISSING_IDS[@]} optional/required package(s) missing — we'll help install them.${C_RST}"
  fi
  local sel=0
  tui_enter
  while true; do
    cols="$(term_cols)"
    w=$(( cols - 4 ))
    (( w > 88 )) && w=88
    (( w < 64 )) && w=64
    local inner=$(( w - 4 ))
    local opts=(
      "Express Install (Recommended — 1 Click)"
      "Customize Step by Step (with Live Previews)"
      "Check My System Only (Zero Changes)"
    )
    local odescs=(
      "Best settings for your PC, safe backup, keeps your keybinds, launches dotz."
      "Pick skin, live-preview all ${#THEME_IDS[@]} themes, tweak performance & keybinds."
      "Read-only system health report — never touches any file."
    )
    frame=$'\n'
    frame+="$(box_top "$w")"$'\n'
    frame+="$(box_line "$w" "${C_GOLD}${C_BOLD}Welcome to dotz!${C_RST}  ${C_CYAN}A fast, customizable Hyprland desktop shell${C_RST}")"$'\n'
    frame+="$(box_line "$w" "${C_DIM}No README required. Every change is backed up and 100% reversible.${C_RST}")"$'\n'
    frame+="$(box_mid "$w")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Detected:${C_RST}  ${SYS_DISTRO}  •  Hyprland ${SYS_HYPR_VER:-not found}  •  ${SYS_RAM_MB} MB RAM")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Status:${C_RST}    ${dep_note}")"$'\n'
    [[ $RECOMMEND_ECO -eq 1 ]] && frame+="$(box_line "$w" "${C_GOLD}${ICO_INFO} Tip:${C_RST}       Express mode will recommend ${C_CYAN}Eco / Low-VRAM${C_RST} for your GPU/RAM.")"$'\n'
    frame+="$(box_mid "$w")"$'\n'
    local i
    for (( i=0; i<3; i++ )); do
      if [[ $i -eq $sel ]]; then
        local lt="${C_GOLD}${ICO_SEL}${C_RST} ${C_BOLD}${opts[$i]}${C_RST}"
        local extra=$(( inner - $(vis_len "$lt") ))
        (( extra < 0 )) && extra=0
        frame+="  ${C_BLUE}${BX_V}${C_RST}${C_BG_SEL} ${lt}${C_BG_SEL}$(repeat_ch " " "$extra") ${C_RST}${C_BLUE}${BX_V}${C_RST}"$'\n'
      else
        frame+="$(box_line "$w" "  ${opts[$i]}")"$'\n'
      fi
    done
    frame+="$(box_mid "$w")"$'\n'
    frame+="$(box_line "$w" "${C_DIM}${odescs[$sel]}${C_RST}")"$'\n'
    frame+="$(box_bot "$w")"$'\n'
    frame+=$'\n'"  ${C_DIM}After install: SUPER = Launcher   SUPER+V = Clipboard   SUPER+SHIFT+T = Themes${C_RST}"$'\n'
    frame+="  ${C_DIM}↑/↓ or j/k Move   Enter Choose   q Quit (nothing changed)${C_RST}"$'\n'

    tui_flush_frame "$frame"
    key="$(read_key)"
    case "$key" in
      UP)    (( sel > 0 )) && sel=$(( sel - 1 )) || sel=2 ;;
      DOWN)  (( sel < 2 )) && sel=$(( sel + 1 )) || sel=0 ;;
      ENTER) TUI_RESULT=$sel; return 0 ;;
      QUIT|ESC|EOF) TUI_RESULT=-1; return 0 ;;
    esac
  done
}

# Breadcrumb rail: shows wizard step progress persistently at the top
wizard_breadcrumbs() {
  local active_step="$1" w="$2"
  local labels=("Mode" "Perf" "Skin" "Theme" "Deps" "Hypr" "Start" "Review")
  local out="" i num mark sep="${C_DIM} › ${C_RST}"
  [[ $USE_UNICODE -eq 0 ]] && sep="${C_DIM} > ${C_RST}"
  for (( i=0; i<${#labels[@]}; i++ )); do
    num=$(( i + 1 ))
    if (( num < active_step )); then
      mark="${C_GREEN}${ICO_OK} ${labels[$i]}${C_RST}"
    elif (( num == active_step )); then
      mark="${C_GOLD}${C_BOLD}${ICO_SEL} ${labels[$i]}${C_RST}"
    else
      mark="${C_DIM}${labels[$i]}${C_RST}"
    fi
    [[ $i -gt 0 ]] && out+="$sep"
    out+="$mark"
  done
  box_line "$w" "${C_CYAN}DOTZ${C_RST} ${C_DIM}${BX_V}${C_RST} ${out}"
}

# Build a miniature live TrueColor mock shell preview array: PREVIEW_LINES[]
PREVIEW_LINES=()
build_theme_preview() {
  local idx="$1" pw="$2"
  PREVIEW_LINES=()
  local name="${THEME_NAMES[$idx]}" kind="${THEME_KINDS[$idx]}"
  local bg="${THEME_SWATCH_BG[$idx]}" surf="${THEME_SWATCH_SURF[$idx]}"
  local bord="${THEME_SWATCH_BORDER[$idx]}" acc="${THEME_SWATCH_ACCENT[$idx]}"
  local sec="${THEME_SWATCH_SEC[$idx]}" txt="${THEME_SWATCH_TEXT[$idx]}"
  local dim="${THEME_SWATCH_DIM[$idx]}" okc="${THEME_SWATCH_OK[$idx]}"
  local dng="${THEME_SWATCH_DANGER[$idx]}"
  local inner=$(( pw - 4 ))
  local p_fg_b p_bg_b p_fg_s p_bg_s p_fg_bd p_bg_a p_bg_sec p_fg_t p_fg_d p_fg_ok p_fg_dn
  p_fg_b="$(ansi_fg_hex "$bg")"
  p_bg_b="$(ansi_bg_hex "$bg")"
  p_bg_s="$(ansi_bg_hex "$surf")"
  p_fg_bd="$(ansi_fg_hex "$bord")"
  p_bg_a="$(ansi_bg_hex "$acc")"
  p_bg_sec="$(ansi_bg_hex "$sec")"
  p_fg_t="$(ansi_fg_hex "$txt")"
  p_fg_d="$(ansi_fg_hex "$dim")"
  p_fg_ok="$(ansi_fg_hex "$okc")"
  p_fg_dn="$(ansi_fg_hex "$dng")"
  local fg_on_sec="$C_BOLD"
  [[ $TERM_COLOR_TIER -ge 3 ]] && fg_on_sec=$'\033[1;38;2;20;18;24m'

  local hline
  hline="$(repeat_ch "$BX_H" "$((pw - 2))")"
  PREVIEW_LINES+=("${p_fg_bd}${BX_TL}${hline}${BX_TR}${C_RST}")

  local hdr_l="${name}"
  local hdr_r="[${kind}]"
  local hpad=$(( inner - ${#hdr_l} - ${#hdr_r} ))
  (( hpad < 1 )) && hpad=1
  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} ${p_fg_t}${C_BOLD}${hdr_l}${C_RST}$(repeat_ch " " "$hpad")${p_fg_d}${hdr_r}${C_RST} ${p_fg_bd}${BX_V}${C_RST}")
  PREVIEW_LINES+=("${p_fg_bd}${BX_ML}${hline}${BX_MR}${C_RST}")

  # Mock Top Bar painted in actual theme colors (exact vis_len alignment)
  local bar_left="${p_bg_a}${p_fg_t}${C_BOLD} 1 ${C_RST}${p_bg_s}${p_fg_d} 2  3  ${p_bg_sec}${fg_on_sec} DOTZ ${C_RST}"
  local bar_right="${p_bg_s}${p_fg_t}10:42 ${C_RST}"
  local bar_gap=$(( inner - $(vis_len "$bar_left") - $(vis_len "$bar_right") ))
  (( bar_gap < 0 )) && bar_gap=0
  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} ${bar_left}${p_bg_s}$(repeat_ch " " "$bar_gap")${bar_right} ${p_fg_bd}${BX_V}${C_RST}")

  # Mock Backdrop spacer
  local bspace
  bspace="$(repeat_ch " " "$inner")"
  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} ${p_bg_b}${bspace}${C_RST} ${p_fg_bd}${BX_V}${C_RST}")

  # Mock Spotlight / Card inside backdrop
  local cw=$(( inner - 4 ))
  local cl=" ${ICO_SEL} Smart Spotlight"
  local cp1=$(( cw - ${#cl} ))
  (( cp1 < 0 )) && cp1=0
  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} ${p_bg_b}  ${p_bg_s}${p_fg_t}${C_BOLD}${cl}$(repeat_ch " " "$cp1")${C_RST}${p_bg_b}  ${C_RST} ${p_fg_bd}${BX_V}${C_RST}")

  local c2="   wcag >= 4.5:1 verified"
  local cp2=$(( cw - ${#c2} ))
  (( cp2 < 0 )) && cp2=0
  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} ${p_bg_b}  ${p_bg_s}${p_fg_d}${c2}$(repeat_ch " " "$cp2")${C_RST}${p_bg_b}  ${C_RST} ${p_fg_bd}${BX_V}${C_RST}")

  local c3_ok=" ${ICO_OK} OK "
  local c3_er=" ${ICO_ERR} ERR "
  local c3_bt=" APPLY "
  local cp3=$(( cw - ${#c3_ok} - ${#c3_er} - ${#c3_bt} - 3 ))
  (( cp3 < 0 )) && cp3=0
  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} ${p_bg_b}  ${p_bg_s}${p_fg_ok}${c3_ok}${p_fg_dn}${c3_er}$(repeat_ch " " "$cp3")${p_bg_a}${p_fg_t}${C_BOLD}${c3_bt}${C_RST}${p_bg_s}   ${C_RST}${p_bg_b}  ${C_RST} ${p_fg_bd}${BX_V}${C_RST}")

  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} ${p_bg_b}${bspace}${C_RST} ${p_fg_bd}${BX_V}${C_RST}")

  # Palette legend
  PREVIEW_LINES+=("${p_fg_bd}${BX_ML}${hline}${BX_MR}${C_RST}")
  local srow
  srow="$(hex_swatch "$bg") ${p_fg_d}bg ${bg}${C_RST}  $(hex_swatch "$surf") ${p_fg_d}sf ${surf}${C_RST}"
  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} $(pad_vis "$srow" "$inner") ${p_fg_bd}${BX_V}${C_RST}")
  local srow2
  srow2="$(hex_swatch "$acc") ${p_fg_d}ac ${acc}${C_RST}  $(hex_swatch "$sec") ${p_fg_d}2nd ${sec}${C_RST}"
  PREVIEW_LINES+=("${p_fg_bd}${BX_V}${C_RST} $(pad_vis "$srow2" "$inner") ${p_fg_bd}${BX_V}${C_RST}")
  PREVIEW_LINES+=("${p_fg_bd}${BX_BL}${hline}${BX_BR}${C_RST}")
}

build_skin_preview() {
  local idx="$1" pw="$2"
  PREVIEW_LINES=()
  local name="${SKIN_NAMES[$idx]}" barpos="${SKIN_BARPOS[$idx]}"
  local status="${SKIN_STATUS[$idx]}" rec="${SKIN_REC_THEME[$idx]:-any}"
  local bg="${SKIN_PREV_BG[$idx]}" surf="${SKIN_PREV_SURF[$idx]}"
  local acc="${SKIN_PREV_ACCENT[$idx]}" gold="${SKIN_PREV_GOLD[$idx]}"
  local inner=$(( pw - 4 ))
  local p_bg_b p_bg_s p_bg_a p_bg_g
  p_bg_b="$(ansi_bg_hex "$bg")"
  p_bg_s="$(ansi_bg_hex "$surf")"
  p_bg_a="$(ansi_bg_hex "$acc")"
  p_bg_g="$(ansi_bg_hex "$gold")"
  local fg_w=""
  [[ $TERM_COLOR_TIER -ge 3 ]] && fg_w=$'\033[1;38;2;245;247;252m'
  local hline
  hline="$(repeat_ch "$BX_H" "$((pw - 2))")"
  PREVIEW_LINES+=("${C_BLUE}${BX_TL}${hline}${BX_TR}${C_RST}")
  PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} $(pad_vis "${C_GOLD}${C_BOLD}${name}${C_RST} ${C_DIM}(${status})${C_RST}" "$inner") ${C_BLUE}${BX_V}${C_RST}")
  PREVIEW_LINES+=("${C_BLUE}${BX_ML}${hline}${BX_MR}${C_RST}")

  local blank
  blank="$(repeat_ch " " "$inner")"
  if [[ "$barpos" == "top" ]]; then
    local sb_left="${p_bg_a}${fg_w} 1 ${p_bg_s} 2 3  ${p_bg_g} DOTZ ${C_RST}"
    local sb_right="${p_bg_s}${fg_w}10:42 ${C_RST}"
    local sb_gap=$(( inner - $(vis_len "$sb_left") - $(vis_len "$sb_right") ))
    (( sb_gap < 0 )) && sb_gap=0
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${sb_left}${p_bg_s}$(repeat_ch " " "$sb_gap")${sb_right} ${C_BLUE}${BX_V}${C_RST}")
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_b}${blank}${C_RST} ${C_BLUE}${BX_V}${C_RST}")
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_b}$(pad_vis "   [ Slanted Hub / Bar Top ]" "$inner")${C_RST} ${C_BLUE}${BX_V}${C_RST}")
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_b}${blank}${C_RST} ${C_BLUE}${BX_V}${C_RST}")
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_b}${blank}${C_RST} ${C_BLUE}${BX_V}${C_RST}")
  else
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_b}${blank}${C_RST} ${C_BLUE}${BX_V}${C_RST}")
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_b}${blank}${C_RST} ${C_BLUE}${BX_V}${C_RST}")
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_b}$(pad_vis "  [ Classic Bottom Hotbar ]" "$inner")${C_RST} ${C_BLUE}${BX_V}${C_RST}")
    local xp="==== XP LEVEL BAR ===="
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_b}$(pad_vis "  ${C_GREEN}${xp}${C_RST}" "$inner")${C_RST} ${C_BLUE}${BX_V}${C_RST}")
    PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} ${p_bg_s}$(pad_vis " [1][2][3][4][5][6][7] 10:42" "$inner")${C_RST} ${C_BLUE}${BX_V}${C_RST}")
  fi

  PREVIEW_LINES+=("${C_BLUE}${BX_ML}${hline}${BX_MR}${C_RST}")
  PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} $(pad_vis "${C_BOLD}Bar:${C_RST} ${barpos}   ${C_BOLD}Rec:${C_RST} ${C_CYAN}${rec}${C_RST}" "$inner") ${C_BLUE}${BX_V}${C_RST}")
  PREVIEW_LINES+=("${C_BLUE}${BX_V}${C_RST} $(pad_vis "$(hex_swatch "$bg") $(hex_swatch "$surf") $(hex_swatch "$acc") $(hex_swatch "$gold") ${C_DIM}preview palette${C_RST}" "$inner") ${C_BLUE}${BX_V}${C_RST}")
  PREVIEW_LINES+=("${C_BLUE}${BX_BL}${hline}${BX_BR}${C_RST}")
}

TUI_RESULT=-1
TUI_WIZARD_STEP=0
TUI_PREVIEW_MODE=""   # "" | "theme" | "skin"

tui_menu() {
  local title="$1" subtitle="$2" sel="$3" count="$4"
  local allow_back="${5:-1}"
  local scroll=0 show_help=0 key cols lines view_h i frame w list_w prev_w use_2col
  tui_enter
  while true; do
    cols="$(term_cols)"
    lines="$(term_lines)"
    w=$(( cols - 4 ))
    (( w > 112 )) && w=112
    (( w < 64 )) && w=64
    use_2col=0
    if [[ -n "$TUI_PREVIEW_MODE" && $cols -ge 96 && $lines -ge 24 ]]; then
      use_2col=1
      prev_w=38
      list_w=$(( w - prev_w - 2 ))
    else
      list_w=$w
      prev_w=0
    fi
    view_h=$(( lines - 12 ))
    (( TUI_WIZARD_STEP > 0 )) && view_h=$(( lines - 14 ))
    (( view_h < 5 )) && view_h=5
    (( sel < scroll )) && scroll=$sel
    (( sel >= scroll + view_h )) && scroll=$(( sel - view_h + 1 ))

    if [[ $use_2col -eq 1 ]]; then
      if [[ "$TUI_PREVIEW_MODE" == "theme" ]]; then build_theme_preview "$sel" "$prev_w"
      else build_skin_preview "$sel" "$prev_w"
      fi
    else
      PREVIEW_LINES=()
    fi

    # Build entire frame into one string for zero-flicker single printf
    frame=""
    frame+=$'\n'
    frame+="$(box_top "$w")"$'\n'
    if [[ $TUI_WIZARD_STEP -gt 0 ]]; then
      frame+="$(wizard_breadcrumbs "$TUI_WIZARD_STEP" "$w")"$'\n'
      frame+="$(box_mid "$w")"$'\n'
    fi
    frame+="$(box_line "$w" "${C_GOLD}${C_BOLD}${title}${C_RST}")"$'\n'
    frame+="$(box_line "$w" "${C_DIM}${subtitle}${C_RST}")"$'\n'
    frame+="$(box_bot "$w")"$'\n'

    local inner_l=$(( list_w - 4 ))
    local ltop lbot
    ltop="  ${C_BLUE}${BX_TL}$(repeat_ch "$BX_H" "$((list_w - 2))")${BX_TR}${C_RST}"
    lbot="  ${C_BLUE}${BX_BL}$(repeat_ch "$BX_H" "$((list_w - 2))")${BX_BR}${C_RST}"

    local rows=() r_idx=0
    rows+=("$ltop")
    for (( i = scroll; i < scroll + view_h; i++ )); do
      if (( i >= count )); then
        rows+=("  ${C_BLUE}${BX_V}${C_RST} $(repeat_ch " " "$inner_l") ${C_BLUE}${BX_V}${C_RST}")
        continue
      fi
      local sw="${MENU_SWATCHES[$i]:-}"
      local bd="${MENU_BADGES[$i]:-}"
      local lbl="${MENU_LABELS[$i]}"
      local content=""
      if [[ $i -eq $sel ]]; then
        content="${C_GOLD}${ICO_SEL}${C_RST} ${C_BOLD}${lbl}${C_RST}"
        [[ -n "$bd" ]] && content+=" ${C_CYAN}[${bd}]${C_RST}"
        [[ -n "$sw" ]] && content+="  ${sw}"
        local padded
        padded="$(pad_vis "$content" "$inner_l")"
        # Re-apply uniform selection background across the entire row cleanly
        local plain_pad
        plain_pad="$(strip_ansi "$content")"
        local extra=$(( inner_l - ${#plain_pad} ))
        (( extra < 0 )) && extra=0
        rows+=("  ${C_BLUE}${BX_V}${C_RST}${C_BG_SEL} ${content}${C_BG_SEL}$(repeat_ch " " "$extra") ${C_RST}${C_BLUE}${BX_V}${C_RST}")
      else
        content="  ${lbl}"
        [[ -n "$bd" ]] && content+=" ${C_DIM}[${bd}]${C_RST}"
        [[ -n "$sw" ]] && content+="  ${sw}"
        rows+=("  ${C_BLUE}${BX_V}${C_RST} $(pad_vis "$content" "$inner_l") ${C_BLUE}${BX_V}${C_RST}")
      fi
    done
    # Scroll indicator row when list exceeds viewport
    if (( count > view_h )); then
      local above=$scroll
      local below=$(( count - scroll - view_h ))
      (( below < 0 )) && below=0
      local pos_str="${C_DIM}${sel+1}/${count}"
      (( above > 0 )) && pos_str+="  ↑${above}"
      (( below > 0 )) && pos_str+="  ↓${below}"
      pos_str+="${C_RST}"
      rows+=("  ${C_BLUE}${BX_V}${C_RST} $(pad_vis "$pos_str" "$inner_l") ${C_BLUE}${BX_V}${C_RST}")
    fi
    rows+=("$lbot")

    local max_rows="${#rows[@]}"
    if [[ $use_2col -eq 1 && ${#PREVIEW_LINES[@]} -gt $max_rows ]]; then
      max_rows="${#PREVIEW_LINES[@]}"
    fi
    for (( r_idx = 0; r_idx < max_rows; r_idx++ )); do
      local left_part="${rows[$r_idx]:-$(repeat_ch " " "$((list_w + 2))")}"
      if [[ $use_2col -eq 1 ]]; then
        local right_part="${PREVIEW_LINES[$r_idx]:-}"
        frame+="${left_part}  ${right_part}"$'\n'
      else
        frame+="${left_part}"$'\n'
      fi
    done

    # Description bar + footer
    local desc="${MENU_DESCS[$sel]:-}"
    if [[ -n "$desc" ]]; then
      frame+=$'\n'"  ${C_CYAN}${ICO_INFO}${C_RST} ${C_DIM}$(trunc_plain "$desc" "$((w - 6))")${C_RST}"$'\n'
    fi
    local foot="  ${C_DIM}↑/↓ j/k Move   PgUp/PgDn Jump   Enter Confirm"
    [[ $allow_back -eq 1 ]] && foot+="   b Back"
    foot+="   q Quit${C_RST}"
    frame+="${foot}"$'\n'

    tui_flush_frame "$frame"

    key="$(read_key)"
    case "$key" in
      UP)    (( sel > 0 )) && sel=$(( sel - 1 )) || sel=$(( count - 1 )) ;;
      DOWN)  (( sel < count - 1 )) && sel=$(( sel + 1 )) || sel=0 ;;
      PGUP)  sel=$(( sel - view_h )); (( sel < 0 )) && sel=0 ;;
      PGDN)  sel=$(( sel + view_h )); (( sel >= count )) && sel=$(( count - 1 )) ;;
      HELP)  show_help=$(( 1 - show_help )) ;;
      ENTER) TUI_RESULT=$sel; return 0 ;;
      BACK|ESC)
        if [[ $allow_back -eq 1 ]]; then TUI_RESULT=-2; return 0; fi ;;
      QUIT|EOF)
        TUI_RESULT=-1; return 0 ;;
    esac
  done
}

tui_checklist() {
  local title="$1" subtitle="$2" count="$3"
  local allow_back="${4:-1}"
  local sel=0 key cols lines view_h scroll=0 i w inner frame
  tui_enter
  while true; do
    cols="$(term_cols)"
    lines="$(term_lines)"
    w=$(( cols - 4 ))
    (( w > 100 )) && w=100
    (( w < 64 )) && w=64
    inner=$(( w - 4 ))
    view_h=$(( lines - 13 ))
    (( TUI_WIZARD_STEP > 0 )) && view_h=$(( lines - 15 ))
    (( view_h < 5 )) && view_h=5
    (( sel < scroll )) && scroll=$sel
    (( sel >= scroll + view_h )) && scroll=$(( sel - view_h + 1 ))

    frame=$'\n'
    frame+="$(box_top "$w")"$'\n'
    if [[ $TUI_WIZARD_STEP -gt 0 ]]; then
      frame+="$(wizard_breadcrumbs "$TUI_WIZARD_STEP" "$w")"$'\n'
      frame+="$(box_mid "$w")"$'\n'
    fi
    frame+="$(box_line "$w" "${C_GOLD}${C_BOLD}${title}${C_RST}")"$'\n'
    frame+="$(box_line "$w" "${C_DIM}${subtitle}${C_RST}")"$'\n'
    frame+="$(box_mid "$w")"$'\n'

    for (( i = scroll; i < scroll + view_h && i < count; i++ )); do
      local mark="${C_DIM}${ICO_CHK_OFF}${C_RST}"
      [[ "${CHK_STATE[$i]}" -eq 1 ]] && mark="${C_GREEN}${ICO_CHK_ON}${C_RST}"
      local line_txt
      if [[ $i -eq $sel ]]; then
        line_txt="${C_GOLD}${ICO_SEL}${C_RST} ${mark} ${C_BOLD}${CHK_LABELS[$i]}${C_RST}"
        local p_len
        p_len="$(vis_len "$line_txt")"
        local extra=$(( inner - p_len ))
        (( extra < 0 )) && extra=0
        frame+="  ${C_BLUE}${BX_V}${C_RST}${C_BG_SEL} ${line_txt}${C_BG_SEL}$(repeat_ch " " "$extra") ${C_RST}${C_BLUE}${BX_V}${C_RST}"$'\n'
      else
        line_txt="  ${mark} ${CHK_LABELS[$i]}"
        frame+="$(box_line "$w" "$line_txt")"$'\n'
      fi
    done

    if (( count > view_h )); then
      frame+="$(box_line "$w" "${C_DIM}Showing $((scroll + 1))-$(( scroll + view_h > count ? count : scroll + view_h )) of ${count}${C_RST}")"$'\n'
    fi
    frame+="$(box_bot "$w")"$'\n'

    if [[ -n "${CHK_DESCS[$sel]:-}" ]]; then
      frame+=$'\n'"  ${C_CYAN}${ICO_INFO}${C_RST} ${C_DIM}$(trunc_plain "${CHK_DESCS[$sel]}" "$((w - 4))")${C_RST}"$'\n'
    fi
    local foot="  ${C_DIM}↑/↓ Move   Space Toggle   a All   n None   Enter Confirm"
    [[ $allow_back -eq 1 ]] && foot+="   b Back"
    foot+="   q Quit${C_RST}"
    frame+="${foot}"$'\n'

    tui_flush_frame "$frame"

    key="$(read_key)"
    case "$key" in
      UP)    (( sel > 0 )) && sel=$(( sel - 1 )) || sel=$(( count - 1 )) ;;
      DOWN)  (( sel < count - 1 )) && sel=$(( sel + 1 )) || sel=0 ;;
      SPACE) CHK_STATE[$sel]=$(( 1 - CHK_STATE[$sel] )) ;;
      ALL)   for (( i=0; i<count; i++ )); do CHK_STATE[$i]=1; done ;;
      NONE)  for (( i=0; i<count; i++ )); do CHK_STATE[$i]=0; done ;;
      ENTER) TUI_RESULT=0; return 0 ;;
      BACK|ESC)
        if [[ $allow_back -eq 1 ]]; then TUI_RESULT=-2; return 0; fi ;;
      QUIT|EOF) TUI_RESULT=-1; return 0 ;;
    esac
  done
}

# Step 8: Framed Review & Confirm Summary Card with live toggles
tui_review_card() {
  local cols w key frame
  tui_enter
  while true; do
    cols="$(term_cols)"
    w=$(( cols - 4 ))
    (( w > 96 )) && w=96
    (( w < 66 )) && w=66
    local sw="" i
    for ((i=0; i<${#THEME_IDS[@]}; i++)); do
      if [[ "${THEME_IDS[$i]}" == "$INIT_THEME" ]]; then
        sw="$(hex_swatch "${THEME_SWATCH_BG[$i]}")$(hex_swatch "${THEME_SWATCH_ACCENT[$i]}")$(hex_swatch "${THEME_SWATCH_SEC[$i]}")"
        break
      fi
    done

    resolve_effective_hypr_mode
    resolve_effective_startup
    local wire_str="${C_DIM}off${C_RST}"
    [[ $DO_WIRE_APPS -eq 1 ]] && wire_str="${C_GREEN}ON (backed up, rollback-safe)${C_RST}"
    local launch_str="${C_DIM}no${C_RST}"
    [[ $DO_LAUNCH -eq 1 ]] && launch_str="${C_GREEN}YES (+ 2.5s health check)${C_RST}"
    local packs_str="none"
    [[ ${#SELECTED_PACKS[@]} -gt 0 ]] && packs_str="${SELECTED_PACKS[*]}"
    [[ $DO_DEPTH_AI -eq 1 ]] && packs_str+=" + depth-ai (~1.2 GB)"
    local ovr_str="0 overridden"
    [[ ${#OVERRIDE_BINDS[@]} -gt 0 ]] && ovr_str="${#OVERRIDE_BINDS[@]} overridden"
    local stop_str="none"
    [[ ${#STOP_CONFLICTS[@]} -gt 0 ]] && stop_str="${STOP_CONFLICTS[*]}"

    frame=$'\n'
    frame+="$(box_top "$w")"$'\n'
    frame+="$(wizard_breadcrumbs 8 "$w")"$'\n'
    frame+="$(box_mid "$w")"$'\n'
    frame+="$(box_line "$w" "${C_GOLD}${C_BOLD}Review & Confirm Installation Plan${C_RST}")"$'\n'
    frame+="$(box_line "$w" "${C_DIM}Nothing has been modified yet. Press Enter to execute atomically.${C_RST}")"$'\n'
    frame+="$(box_mid "$w")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Install Mode:${C_RST}   ${C_CYAN}${MODE}${C_RST}  (${TARGET_SHELL})")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Performance:${C_RST}    ${C_CYAN}${PROFILE}${C_RST}$( [[ $LOW_VRAM -eq 1 ]] && echo " ${C_GOLD}[low-vram]${C_RST}" )")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}UI Skin:${C_RST}        ${C_GOLD}${INIT_SKIN:-default}${C_RST}")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Color Theme:${C_RST}    ${C_GOLD}${INIT_THEME:-default}${C_RST}  ${sw}")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Dep Packs:${C_RST}      ${packs_str}")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Hyprland:${C_RST}       mode=${HYPR_MODE} • binds=${BINDS_PRESET} • conflicts=${#BIND_CONFLICTS[@]} (${ovr_str})")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Stop Daemons:${C_RST}   ${stop_str}")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Startup:${C_RST}        ${STARTUP_MODE}")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Backup:${C_RST}         $( [[ $DO_BACKUP -eq 1 ]] && echo "Timestamped (preserves original pre-dotz)" || echo "Disabled (--no-backup)" )")"$'\n'
    frame+="$(box_mid "$w")"$'\n'
    frame+="$(box_line "$w" "${C_CYAN}[w]${C_RST} Theme Engine App Wiring:  ${wire_str}")"$'\n'
    frame+="$(box_line "$w" "${C_CYAN}[l]${C_RST} Launch + Health Check:    ${launch_str}")"$'\n'
    frame+="$(box_bot "$w")"$'\n'
    frame+=$'\n'"  ${C_DIM}Enter Install Now   w Toggle Wiring   l Toggle Launch   b Back   q Quit${C_RST}"$'\n'

    tui_flush_frame "$frame"
    key="$(read_key)"
    case "$key" in
      WIRE)   DO_WIRE_APPS=$(( 1 - DO_WIRE_APPS )) ;;
      LAUNCH) DO_LAUNCH=$(( 1 - DO_LAUNCH )) ;;
      ENTER)  TUI_RESULT=0; return 0 ;;
      BACK|ESC) TUI_RESULT=-2; return 0 ;;
      QUIT|EOF) TUI_RESULT=-1; return 0 ;;
    esac
  done
}

# Live 5-line rolling framed runner for long tasks (C11 builds, venv, pip)
run_with_spinner() {
  local label="$1"
  shift
  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] $label${C_RST}"
    return 0
  fi
  if [[ ! -t 1 || $PLAIN_MODE -eq 1 ]]; then
    "$@" 2>&1 | tee -a "${TX_LOG_FILE:-/dev/null}"
    return "${PIPESTATUS[0]}"
  fi
  local tmp_out t0 fi=0 spin_n="${#SPINNER_FRAMES[@]}" rc=0 w inner cols
  cols="$(term_cols)"
  w=$(( cols - 4 ))
  (( w > 82 )) && w=82
  (( w < 58 )) && w=58
  inner=$(( w - 4 ))
  tmp_out="$(mktemp -t dotz-step-XXXXXX.log)"
  t0="$(date +%s)"
  "$@" >"$tmp_out" 2>&1 &
  local pid=$!
  local drawn=0
  printf '\033[?25l'
  CURSOR_HIDDEN=1
  while kill -0 "$pid" 2>/dev/null; do
    local elapsed=$(( $(date +%s) - t0 ))
    local lines_buf=() ln
    while IFS= read -r ln; do lines_buf+=("$ln"); done < <(tail -n 5 "$tmp_out" 2>/dev/null || true)
    local sframe=""
    sframe+="$(box_top "$w" "$C_CYAN")"$'\n'
    sframe+="$(box_line "$w" "${C_CYAN}${SPINNER_FRAMES[$fi]}${C_RST} ${C_BOLD}${label}${C_RST}  ${C_DIM}${elapsed}s elapsed${C_RST}" "$C_CYAN")"$'\n'
    local row
    for (( row=0; row<5; row++ )); do
      local txt="${lines_buf[$row]:-}"
      sframe+="$(box_line "$w" "${C_DIM}$(trunc_plain "$txt" "$inner")${C_RST}" "$C_CYAN")"$'\n'
    done
    sframe+="$(box_bot "$w" "$C_CYAN")"$'\n'
    if [[ $drawn -eq 1 ]]; then
      printf '\033[?2026h\033[8A%s\033[?2026l' "$sframe"
    else
      printf '\033[?2026h%s\033[?2026l' "$sframe"
    fi
    drawn=1
    fi=$(( (fi + 1) % spin_n ))
    sleep 0.12
  done
  wait "$pid" || rc=$?
  local elapsed=$(( $(date +%s) - t0 ))
  if [[ -n "$TX_LOG_FILE" ]]; then cat "$tmp_out" >> "$TX_LOG_FILE" 2>/dev/null || true; fi
  if [[ $drawn -eq 1 ]]; then
    printf '\033[?2026h\033[8A\033[J\033[?25h\033[?2026l'
  else
    printf '\033[?25h'
  fi
  CURSOR_HIDDEN=0
  if [[ $rc -eq 0 ]]; then
    ok "${label} ${C_DIM}(${elapsed}s)${C_RST}"
  else
    fail "${label} ${C_RED}(failed in ${elapsed}s)${C_RST}"
    tail -n 6 "$tmp_out" | sed 's/^/      /' >&2
  fi
  rm -f "$tmp_out"
  return "$rc"
}

# ---------- Interactive Wizard ----------
run_interactive_wizard() {
  WIZARD_RAN=1
  TUI_WIZARD_STEP=0
  TUI_PREVIEW_MODE=""

  # If existing install, show Mode Hub first
  if [[ $EXISTING_INSTALL -eq 1 ]]; then
    MENU_LABELS=("Update / Sync" "Repair / Doctor" "Reconfigure" "Fresh Reinstall")
    MENU_DESCS=(
      "Fast: rebuild changed C11 binaries, refresh permissions & drop-in, reload."
      "Rebuild binaries, fix permissions, reset boot-guard.json, verify configs."
      "Re-run skin, theme, profile, keybind & startup wizard (keeps data & backup)."
      "Full fresh wizard including dependency check."
    )
    MENU_BADGES=("FAST" "FIX" "CONFIG" "FULL")
    MENU_SWATCHES=("" "" "" "")
    tui_menu "dotz Already Installed (mode: ${EXISTING_MODE})" "Choose what you'd like to do:" 0 4 0
    case "$TUI_RESULT" in
      -1) tui_leave; echo "Cancelled."; exit 0 ;;
      0)  ACTION="update"; tui_leave; return 0 ;;
      1)  ACTION="repair"; tui_leave; return 0 ;;
      2)  ACTION="install" ;;
      3)  ACTION="install" ;;
    esac
  fi

  local def_skin_idx=0 def_theme_idx=0 i step=1
  [[ -z "$INIT_SKIN" && ${#SKIN_IDS[@]} -gt 0 ]] && INIT_SKIN="${SKIN_IDS[0]}"
  for ((i=0; i<${#SKIN_IDS[@]}; i++)); do [[ "${SKIN_IDS[$i]}" == "$INIT_SKIN" ]] && def_skin_idx=$i; done
  # Default launch prompt ON in interactive flow unless explicitly unset
  [[ $DO_LAUNCH -eq 0 ]] && DO_LAUNCH=1

  # Friendly first-time Welcome screen (1-click Express Install vs Step-by-Step vs Doctor)
  if [[ $EXISTING_INSTALL -eq 0 && $CLI_MODE -eq 0 && $CLI_PROFILE -eq 0 && $CLI_SKIN -eq 0 && $CLI_THEME -eq 0 ]]; then
    tui_welcome_screen
    case "$TUI_RESULT" in
      -1) tui_leave; echo "Cancelled — nothing was changed."; exit 0 ;;
      2)  ACTION="doctor"; tui_leave; return 0 ;;
      0)  # Express Install: smart defaults straight to Review & Confirm Card!
          MODE="link"
          if [[ $RECOMMEND_ECO -eq 1 ]]; then PROFILE="eco"; LOW_VRAM=1
          else PROFILE="balanced"; LOW_VRAM=0; fi
          skin_exists "mania" && INIT_SKIN="mania"
          theme_exists "mania-enhanced" && INIT_THEME="mania-enhanced"
          HYPR_MODE="auto"; BINDS_PRESET="full"
          STARTUP_MODE="auto"; DO_LAUNCH=1
          resolve_effective_hypr_mode
          resolve_effective_startup
          scan_bind_conflicts "$BINDS_PRESET"
          step=8 ;;
      1)  step=1 ;;
    esac
  fi

  while [[ $step -le 8 ]]; do
    TUI_PREVIEW_MODE=""
    TUI_WIZARD_STEP=$step
    case "$step" in
      1) # Install mode
        if [[ $CLI_MODE -eq 1 ]]; then step=2; continue; fi
        MENU_LABELS=("Link to this folder (Recommended)" "Copy files (Standalone)")
        MENU_DESCS=(
          "Keeps dotz linked to this cloned folder — update anytime with 'git pull'."
          "Copies dotz into ~/.config/quickshell/dotz — safe to delete this folder later."
        )
        MENU_BADGES=("LIVE" "COPY")
        MENU_SWATCHES=("" "")
        tui_menu "Install Mode" "How should dotz be installed?" 0 2 0
        [[ $TUI_RESULT -eq -1 ]] && { tui_leave; echo "Cancelled."; exit 0; }
        [[ $TUI_RESULT -eq 0 ]] && MODE="link" || MODE="copy"
        step=2 ;;

      2) # Performance profile
        if [[ $CLI_PROFILE -eq 1 ]]; then step=3; continue; fi
        local def_p=0
        [[ $RECOMMEND_ECO -eq 1 ]] && def_p=3
        MENU_LABELS=("Balanced / Smooth" "Snappy" "Battery Saver" "Eco / Low-VRAM")
        MENU_DESCS=(
          "Full animations, 2s meters, 320ms overlay hold, 2.5s GC."
          "Fast 1.5s meters and longer 700ms overlay cache for instant reopen."
          "5s meters, reduced motion, no ambient rings, fast 1s GC cleanup."
          "Enables QSG_RENDER_LOOP=basic (~halves VRAM, disables Depth/previews/OCR, clip cap 100; may hitch slightly)."
        )
        MENU_BADGES=("DEFAULT" "FAST" "POWER" "$( [[ $RECOMMEND_ECO -eq 1 ]] && echo REC || echo LOW-RAM )")
        MENU_SWATCHES=("" "" "" "")
        tui_menu "Performance Profile" "Tuned for your ${SYS_RAM_MB} MB RAM / ${SYS_VRAM_MB} MB VRAM hardware" "$def_p" 4 1
        case "$TUI_RESULT" in
          -1) tui_leave; echo "Cancelled."; exit 0 ;;
          -2) step=1; continue ;;
          0)  PROFILE="balanced"; LOW_VRAM=0 ;;
          1)  PROFILE="snappy"; LOW_VRAM=0 ;;
          2)  PROFILE="battery"; LOW_VRAM=0 ;;
          3)  PROFILE="eco"; LOW_VRAM=1 ;;
        esac
        step=3 ;;

      3) # UI Skin (wide two-column live wireframe preview!)
        if [[ $CLI_SKIN -eq 1 || ${#SKIN_IDS[@]} -eq 0 ]]; then step=4; continue; fi
        TUI_PREVIEW_MODE="skin"
        MENU_LABELS=(); MENU_DESCS=(); MENU_BADGES=(); MENU_SWATCHES=()
        for ((i=0; i<${#SKIN_IDS[@]}; i++)); do
          MENU_LABELS+=("${SKIN_NAMES[$i]}")
          MENU_DESCS+=("${SKIN_DESCS[$i]} (bar: ${SKIN_BARPOS[$i]}, rec theme: ${SKIN_REC_THEME[$i]:-any})")
          MENU_BADGES+=("${SKIN_BARPOS[$i]^} • ${SKIN_STATUS[$i]}")
          MENU_SWATCHES+=("$(hex_swatch "${SKIN_PREV_BG[$i]}")$(hex_swatch "${SKIN_PREV_ACCENT[$i]}")$(hex_swatch "${SKIN_PREV_GOLD[$i]}")")
        done
        tui_menu "UI Shell Skin" "Orthogonal from color themes — switch anytime in Settings" "$def_skin_idx" "${#SKIN_IDS[@]}" 1
        case "$TUI_RESULT" in
          -1) tui_leave; echo "Cancelled."; exit 0 ;;
          -2) step=2; continue ;;
          *)  INIT_SKIN="${SKIN_IDS[$TUI_RESULT]}"; def_skin_idx=$TUI_RESULT ;;
        esac
        step=4 ;;

      4) # Color Theme (wide two-column live TrueColor desktop preview!)
        if [[ $CLI_THEME -eq 1 || ${#THEME_IDS[@]} -eq 0 ]]; then step=5; continue; fi
        TUI_PREVIEW_MODE="theme"
        local rec_t
        rec_t="$(skin_rec_theme "$INIT_SKIN")"
        MENU_LABELS=(); MENU_DESCS=(); MENU_BADGES=(); MENU_SWATCHES=()
        def_theme_idx=0
        for ((i=0; i<${#THEME_IDS[@]}; i++)); do
          MENU_LABELS+=("${THEME_NAMES[$i]}")
          MENU_DESCS+=("${THEME_DESCS[$i]:-${THEME_IDS[$i]}} (${THEME_KINDS[$i]})")
          local badge="${THEME_KINDS[$i]}"
          if [[ -n "$rec_t" && "${THEME_IDS[$i]}" == "$rec_t" ]]; then
            badge="REC • ${THEME_KINDS[$i]}"
            def_theme_idx=$i
          fi
          MENU_BADGES+=("$badge")
          MENU_SWATCHES+=("$(hex_swatch "${THEME_SWATCH_BG[$i]}")$(hex_swatch "${THEME_SWATCH_SURF[$i]}")$(hex_swatch "${THEME_SWATCH_ACCENT[$i]}")$(hex_swatch "${THEME_SWATCH_SEC[$i]}")")
        done
        tui_menu "Color Theme (${#THEME_IDS[@]} palettes)" "WCAG >= 4.5:1 audited pure v2 palettes — live preview on right" "$def_theme_idx" "${#THEME_IDS[@]}" 1
        case "$TUI_RESULT" in
          -1) tui_leave; echo "Cancelled."; exit 0 ;;
          -2) step=3; continue ;;
          *)  INIT_THEME="${THEME_IDS[$TUI_RESULT]}" ;;
        esac
        step=5 ;;

      5) # Feature Dependency Packs
        if [[ $CLI_DEPS -eq 1 || $SYS_IMMUTABLE -eq 1 ]]; then step=6; continue; fi
        local all_packs=(core build cc media capture spot py)
        CHK_LABELS=(); CHK_DESCS=(); CHK_STATE=()
        for p in "${all_packs[@]}"; do
          CHK_LABELS+=("$(pack_label "$p")")
          local miss_cnt=0 id
          for id in $(pack_ids "$p"); do id_installed "$id" || miss_cnt=$(( miss_cnt + 1 )); done
          if [[ $miss_cnt -eq 0 ]]; then
            CHK_DESCS+=("All packages in this pack are already installed.")
            CHK_STATE+=(0)
          else
            CHK_DESCS+=("${miss_cnt} missing package(s) in this pack.")
            CHK_STATE+=(1)
          fi
        done
        CHK_LABELS+=("AI Depth Cutouts (rembg venv, ~1.2 GB)")
        CHK_DESCS+=("Optional neural cutout backend installed into ~/.local/share/dotz/depth-venv.")
        CHK_STATE+=("$DO_DEPTH_AI")
        tui_checklist "Feature Dependency Packs" "Auto-install missing packages via ${SYS_PKG_MGR}" 8 1
        case "$TUI_RESULT" in
          -1) tui_leave; echo "Cancelled."; exit 0 ;;
          -2) step=4; continue ;;
          0)
            SELECTED_PACKS=()
            for ((i=0; i<7; i++)); do
              [[ "${CHK_STATE[$i]}" -eq 1 ]] && SELECTED_PACKS+=("${all_packs[$i]}")
            done
            DO_DEPTH_AI="${CHK_STATE[7]}" ;;
        esac
        step=6 ;;

      6) # Hyprland integration, Keybind Conflict Resolver, Competing Daemons
        if [[ $CLI_HYPR -eq 0 || $CLI_BINDS -eq 0 ]]; then
          MENU_LABELS=(
            "Full Preset (Recommended)"
            "Minimal Preset"
            "Rules & Autostart Only (No Binds)"
            "Skip Hyprland Changes"
          )
          MENU_DESCS=(
            "Layer/window rules (incl. no_screen_share) + smart binds for all 25 GlobalShortcuts."
            "Rules + 6 essentials: Launcher, Clipboard, Lock, Task Manager, Power, Edit Mode."
            "Only adds layer/window rules (no keybinds touched)."
            "Leaves ~/.config/hypr completely untouched."
          )
          MENU_BADGES=("25" "6" "RULES" "NONE")
          MENU_SWATCHES=("" "" "" "")
          tui_menu "Hyprland Integration (${SYS_HYPR_DETECTED_MODE})" "Rules include ^dotz-rec-.* no_screen_share = true" 0 4 1
          case "$TUI_RESULT" in
            -1) tui_leave; echo "Cancelled."; exit 0 ;;
            -2) step=5; continue ;;
            0)  HYPR_MODE="auto"; BINDS_PRESET="full" ;;
            1)  HYPR_MODE="auto"; BINDS_PRESET="minimal" ;;
            2)  HYPR_MODE="auto"; BINDS_PRESET="none" ;;
            3)  HYPR_MODE="none"; BINDS_PRESET="none" ;;
          esac
        fi

        # Interactive per-keybind conflict resolver
        OVERRIDE_BINDS=()
        scan_bind_conflicts "$BINDS_PRESET"
        if [[ "$HYPR_MODE" != "none" && ${#BIND_CONFLICTS[@]} -gt 0 && $FORCE_BINDS -eq 0 ]]; then
          CHK_LABELS=(); CHK_DESCS=(); CHK_STATE=()
          for ((i=0; i<${#BIND_CONFLICTS[@]}; i++)); do
            CHK_LABELS+=("Override: ${BIND_CONFLICTS[$i]}")
            CHK_DESCS+=("Unchecked = safe SKIP (keep your existing bind). Checked = emit dotz bind anyway.")
            CHK_STATE+=(0)
          done
          tui_checklist "Keybind Conflict Resolver (${#BIND_CONFLICTS[@]} found)" "Toggle any colliding bind you want dotz to override" "${#BIND_CONFLICTS[@]}" 1
          case "$TUI_RESULT" in
            -1) tui_leave; echo "Cancelled."; exit 0 ;;
            -2) continue ;;
            0)
              for ((i=0; i<${#BIND_CONFLICTS[@]}; i++)); do
                [[ "${CHK_STATE[$i]}" -eq 1 ]] && OVERRIDE_BINDS+=("${BIND_CONFLICTS[$i]}")
              done ;;
          esac
        fi

        # Opt-in competing daemons stopper
        STOP_CONFLICTS=()
        if [[ ${#RUNNING_CONFLICTS[@]} -gt 0 ]]; then
          CHK_LABELS=(); CHK_DESCS=(); CHK_STATE=()
          for ((i=0; i<${#RUNNING_CONFLICTS[@]}; i++)); do
            CHK_LABELS+=("Stop running '${RUNNING_CONFLICTS[$i]}'")
            CHK_DESCS+=("Unchecked = leave untouched. Checked = stop cleanly before launching dotz.")
            CHK_STATE+=(0)
          done
          tui_checklist "Competing Daemons Detected" "Optional — nothing is ever stopped without your check" "${#RUNNING_CONFLICTS[@]}" 1
          case "$TUI_RESULT" in
            -1) tui_leave; echo "Cancelled."; exit 0 ;;
            -2) continue ;;
            0)
              for ((i=0; i<${#RUNNING_CONFLICTS[@]}; i++)); do
                [[ "${CHK_STATE[$i]}" -eq 1 ]] && STOP_CONFLICTS+=("${RUNNING_CONFLICTS[$i]}")
              done ;;
          esac
        fi
        step=7 ;;

      7) # Startup method
        if [[ $CLI_STARTUP -eq 1 ]]; then step=8; continue; fi
        MENU_LABELS=("Auto-start & crash recovery (Recommended)" "Start from Hyprland config" "Manual start only")
        MENU_DESCS=(
          "Uses systemd --user dotz.service so Settings 'RESTART SHELL' and crash recovery work."
          "Starts dotz when Hyprland loads (no systemd user service created)."
          "Don't auto-start — launch anytime by running start-dotz.sh."
        )
        MENU_BADGES=("REC" "HYPR" "MANUAL")
        MENU_SWATCHES=("" "" "")
        tui_menu "Startup Method" "How should dotz start on login?" 0 3 1
        case "$TUI_RESULT" in
          -1) tui_leave; echo "Cancelled."; exit 0 ;;
          -2) step=6; continue ;;
          0)  STARTUP_MODE="systemd" ;;
          1)  STARTUP_MODE="hyprland" ;;
          2)  STARTUP_MODE="manual" ;;
        esac
        step=8 ;;

      8) # Review & Confirm Card (with live [w] wire-apps and [l] launch toggles!)
        tui_review_card
        case "$TUI_RESULT" in
          -1) tui_leave; echo "Cancelled."; exit 0 ;;
          -2) step=7; continue ;;
          0)  break ;;
        esac ;;
    esac
  done

  TUI_WIZARD_STEP=0
  TUI_PREVIEW_MODE=""
  tui_leave
}

# ---------- Resolve Effective Modes ----------
resolve_effective_hypr_mode() {
  if [[ "$HYPR_MODE" == "auto" ]]; then
    if [[ "$SYS_HYPR_DETECTED_MODE" == "lua" ]]; then HYPR_MODE="lua"
    elif [[ "$SYS_HYPR_DETECTED_MODE" == "conf" ]]; then HYPR_MODE="conf"
    elif [[ $SYS_HYPR_MAJOR -eq 0 && $SYS_HYPR_MINOR -lt 45 && $SYS_HYPR_MAJOR -gt 0 ]]; then HYPR_MODE="conf"
    else HYPR_MODE="lua"
    fi
  fi
}

resolve_effective_startup() {
  if [[ "$STARTUP_MODE" == "auto" ]]; then
    if command -v systemctl >/dev/null 2>&1 && systemctl --user list-units >/dev/null 2>&1; then
      STARTUP_MODE="systemd"
    elif [[ "$HYPR_MODE" != "none" ]]; then
      STARTUP_MODE="hyprland"
    else
      STARTUP_MODE="manual"
    fi
  fi
}

# ---------- Package Installer ----------
install_deps() {
  resolve_packs_from_spec "$DEPS_SPEC"
  if [[ ${#SELECTED_PACKS[@]} -eq 0 ]]; then
    info "Skipped dependency installation."
    return 0
  fi
  collect_missing_deps
  if [[ ${#MISSING_IDS[@]} -eq 0 ]]; then
    ok "All selected dependencies are already installed!"
    return 0
  fi
  if [[ $SYS_IMMUTABLE -eq 1 ]]; then
    warn "Immutable/declarative system detected ($SYS_IMMUTABLE_REASON) — skipping imperative install."
    info "Please add these dependencies declaratively/layered: ${C_GOLD}${MISSING_IDS[*]}${C_RST}"
    return 0
  fi
  if [[ "$SYS_PKG_MGR" == "unknown" || "$SYS_PKG_MGR" == "nix" ]]; then
    warn "Package manager '$SYS_PKG_MGR' requires manual install for: ${MISSING_IDS[*]}"
    return 0
  fi

  local pkgs=() unmapped=() id p
  for id in "${MISSING_IDS[@]}"; do
    p="$(map_pkg "$SYS_PKG_MGR" "$id")"
    if [[ -n "$p" ]]; then
      # Dedupe
      local seen=0 x
      for x in "${pkgs[@]:-}"; do [[ "$x" == "$p" ]] && seen=1; done
      [[ $seen -eq 0 ]] && pkgs+=("$p")
    else
      unmapped+=("$id")
    fi
  done

  local sudo_cmd=""
  [[ $EUID -ne 0 ]] && command -v sudo >/dev/null 2>&1 && sudo_cmd="sudo"

  if [[ ${#pkgs[@]} -gt 0 ]]; then
    info "Installing via ${C_CYAN}${SYS_PKG_MGR}${C_RST}: ${C_GOLD}${pkgs[*]}${C_RST}"
    case "$SYS_PKG_MGR" in
      pacman)
        local repo_pkgs=() aur_pkgs=()
        for p in "${pkgs[@]}"; do
          if pacman -Si "$p" >/dev/null 2>&1; then repo_pkgs+=("$p")
          else aur_pkgs+=("$p")
          fi
        done
        if [[ ${#repo_pkgs[@]} -gt 0 ]]; then
          run_cmd ${sudo_cmd:+$sudo_cmd} pacman -S --needed --noconfirm "${repo_pkgs[@]}" || warn "Some pacman packages failed to install."
        fi
        for p in "${aur_pkgs[@]:-}"; do
          [[ -n "$p" ]] || continue
          if [[ -n "$SYS_AUR_HELPER" ]]; then
            run_cmd "$SYS_AUR_HELPER" -S --needed --noconfirm "$p" || warn "Optional AUR package '$p' failed."
          else
            warn "Install AUR package manually: $p"
          fi
        done ;;
      dnf)
        run_cmd ${sudo_cmd:+$sudo_cmd} dnf install -y "${pkgs[@]}" || warn "Some dnf packages failed (enable COPR for quickshell/gpu-screen-recorder)." ;;
      apt)
        run_cmd ${sudo_cmd:+$sudo_cmd} apt-get update || true
        run_cmd ${sudo_cmd:+$sudo_cmd} apt-get install -y "${pkgs[@]}" || warn "Some apt packages failed."
        [[ " ${pkgs[*]} " == *" fd-find "* ]] && info "Note: Debian/Ubuntu installs fd as 'fdfind'." ;;
      zypper)
        run_cmd ${sudo_cmd:+$sudo_cmd} zypper install -y "${pkgs[@]}" || warn "Some zypper packages failed." ;;
      xbps)
        run_cmd ${sudo_cmd:+$sudo_cmd} xbps-install -Sy "${pkgs[@]}" || warn "Some xbps packages failed." ;;
      apk)
        run_cmd ${sudo_cmd:+$sudo_cmd} apk add "${pkgs[@]}" || warn "Some apk packages failed." ;;
    esac
  fi

  for id in "${unmapped[@]:-}"; do
    [[ -n "$id" ]] || continue
    case "$id" in
      quickshell) warn "Install Quickshell manually: https://quickshell.org/ (Fedora COPR: errornointernet/quickshell)" ;;
      nerd-font)  warn "Install JetBrainsMono Nerd Font: https://www.nerdfonts.com/" ;;
      gpu-screen-recorder) warn "Optional: install gpu-screen-recorder for hardware-accelerated recording" ;;
      hyprsunset) warn "Optional: install hyprsunset for Night Light support" ;;
    esac
  done

  if [[ $DRY_RUN -eq 0 ]] && command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f >/dev/null 2>&1 || true
  fi
}

# ---------- Backup Helpers ----------
STAMP="$(date +%Y-%m-%d_%H%M%S)"
BACKUP_DIR="$BACKUP_ROOT/$STAMP"
BACKED_UP=0

ensure_unique_backup_dir() {
  local base="$BACKUP_ROOT/$STAMP" n=2
  BACKUP_DIR="$base"
  while [[ -e "$BACKUP_DIR" ]]; do
    BACKUP_DIR="${base}-${n}"
    n=$(( n + 1 ))
  done
}

backup_path() {
  local p="$1"
  [[ $DO_BACKUP -eq 1 ]] || return 0
  [[ -e "$p" || -L "$p" ]] || return 0
  local rel="${p#$HOME/}"
  local dest="$BACKUP_DIR/$rel"
  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] backup ~/$rel -> $BACKUP_DIR/${C_RST}"
    BACKED_UP=1
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  if [[ -L "$p" ]]; then
    cp -P "$p" "$dest"
  else
    cp -a "$p" "$dest"
  fi
  BACKED_UP=1
  ok "Backed up ~/$rel"
}

# ---------- Safe Atomic JSON Merger ----------
merge_config_json() {
  local cfg_path="$DOTZ_CFG_DIR/config.json"
  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] merge theme='${INIT_THEME:-keep}', skin='${INIT_SKIN:-keep}', profile='${PROFILE}' into $cfg_path (0600)${C_RST}"
    return 0
  fi
  mkdir -p "$DOTZ_CFG_DIR"
  if ! command -v python3 >/dev/null 2>&1; then
    if [[ ! -f "$cfg_path" ]]; then
      tx_record_create "$cfg_path"
      umask 0077
      printf '{\n  "theme": {"active": "%s"},\n  "plugins": {"ui": "%s"}\n}\n' \
        "${INIT_THEME:-mania-enhanced}" "${INIT_SKIN:-mania}" > "$cfg_path"
      chmod 0600 "$cfg_path"
      ok "Created minimal $cfg_path (python3 missing)"
    else
      warn "python3 not installed — left existing $cfg_path untouched."
    fi
    return 0
  fi

  if [[ -f "$cfg_path" ]]; then tx_record_replace "$cfg_path"; else tx_record_create "$cfg_path"; fi
  python3 - "$cfg_path" "$INIT_THEME" "$INIT_SKIN" "$PROFILE" "$LOW_VRAM" "$STAMP" <<'PY'
import json, os, shutil, sys, tempfile
cfg_path, theme, skin, profile, low_vram_s, stamp = sys.argv[1:7]
low_vram = (low_vram_s == "1")
data = {}
if os.path.isfile(cfg_path):
    try:
        with open(cfg_path, "r", encoding="utf-8") as fh:
            loaded = json.load(fh)
        if isinstance(loaded, dict):
            data = loaded
    except Exception:
        broken = f"{cfg_path}.broken-{stamp}"
        shutil.copy2(cfg_path, broken)
        print(f"WARN_BROKEN:{broken}", flush=True)
        data = {}

def set_nested(root, key, val):
    parts = key.split(".")
    cur = root
    for p in parts[:-1]:
        if not isinstance(cur.get(p), dict):
            cur[p] = {}
        cur = cur[p]
    cur[parts[-1]] = val

if theme:
    set_nested(data, "theme.active", theme)
if skin:
    set_nested(data, "plugins.ui", skin)

profiles = {
    "balanced": {
        "stats.intervalMs": 2000,
        "motion.reduced": False,
        "motion.ambientRings": True,
        "motion.overlayUnloadHoldMs": 320,
        "motion.idleGcDelayMs": 2500,
    },
    "snappy": {
        "stats.intervalMs": 1500,
        "motion.reduced": False,
        "motion.ambientRings": True,
        "motion.overlayUnloadHoldMs": 700,
        "motion.idleGcDelayMs": 4000,
    },
    "battery": {
        "stats.intervalMs": 5000,
        "motion.reduced": True,
        "motion.ambientRings": False,
        "motion.overlayUnloadHoldMs": 120,
        "motion.idleGcDelayMs": 1000,
    },
    "eco": {
        "stats.intervalMs": 4000,
        "motion.reduced": True,
        "motion.ambientRings": False,
        "motion.overlayUnloadHoldMs": 120,
        "motion.idleGcDelayMs": 1000,
        "clipboard.maxEntries": 100,
        "clipboard.linkPreviews": False,
        "clipboard.autoOcr": False,
    },
}
for k, v in profiles.get(profile, {}).items():
    set_nested(data, k, v)

d = os.path.dirname(cfg_path)
os.makedirs(d, exist_ok=True)
fd, tmp = tempfile.mkstemp(prefix=".config-", suffix=".tmp", dir=d)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=2)
        fh.write("\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, cfg_path)
except Exception:
    try: os.unlink(tmp)
    except OSError: pass
    raise
PY
  ok "Merged settings into $cfg_path (profile=${PROFILE}, 0600)"

  # Manage low-vram flag
  if [[ $LOW_VRAM -eq 1 ]]; then
    if [[ ! -f "$LOW_VRAM_FLAG" ]]; then tx_record_create "$LOW_VRAM_FLAG"; fi
    : > "$LOW_VRAM_FLAG"
    chmod 0600 "$LOW_VRAM_FLAG"
    ok "Enabled Ultra-Low VRAM flag ($LOW_VRAM_FLAG)"
  elif [[ $CLI_PROFILE -eq 1 && "$PROFILE" != "eco" && -f "$LOW_VRAM_FLAG" ]]; then
    tx_record_replace "$LOW_VRAM_FLAG"
    rm -f "$LOW_VRAM_FLAG"
    info "Disabled Ultra-Low VRAM flag ($LOW_VRAM_FLAG)"
  fi
}

# ---------- Write Manifest ----------
write_manifest() {
  local final_backup="" built_bins=""
  if [[ $BACKED_UP -eq 1 && $EXISTING_INSTALL -eq 0 ]]; then
    final_backup="$BACKUP_DIR"
  elif [[ -n "$EXISTING_BACKUP" ]]; then
    final_backup="$EXISTING_BACKUP"
  elif [[ $BACKED_UP -eq 1 ]]; then
    final_backup="$BACKUP_DIR"
  fi
  local b
  for b in taskmgr-probe/taskmgr-probe theme-engine/dotz-theme dotz-vault/dotz-vault \
           extract-palette/dotz-palette depth-mask/dotz-mask dotz-clip/dotz-clip \
           dotz-discover/dotz-discover dotz-link/dotz-link; do
    if [[ -x "$SRC_SHELL/scripts/$b" ]]; then
      built_bins+="${built_bins:+,}$(basename "$b")"
    fi
  done
  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] write $MANIFEST (mode=$MODE, profile=$PROFILE, hypr=$HYPR_MODE, binds=$BINDS_PRESET, startup=$STARTUP_MODE)${C_RST}"
    return 0
  fi
  mkdir -p "$DOTZ_DATA_DIR"
  if [[ -f "$MANIFEST" ]]; then tx_record_replace "$MANIFEST"; else tx_record_create "$MANIFEST"; fi
  cat > "$MANIFEST" <<EOF
installed_at=$STAMP
repo_dir=$REPO_DIR
git_rev=$EXISTING_GIT_REV
mode=$MODE
target_shell=$TARGET_SHELL
backup_dir=$final_backup
profile=$PROFILE
skin=${INIT_SKIN}
theme=${INIT_THEME}
hypr_mode=$HYPR_MODE
binds_mode=$BINDS_PRESET
systemd_enabled=$( [[ "$STARTUP_MODE" == "systemd" ]] && echo 1 || echo 0 )
low_vram=$LOW_VRAM
built_binaries=$built_bins
EOF
  chmod 0600 "$MANIFEST"
}

# ---------- Write Hyprland Drop-In ----------
has_hypr_rule() {
  # Returns 0 if another Hyprland file (excluding dotz.lua/dotz.conf) already defines rule name/pattern
  local needle="$1" f
  [[ -d "$HYPR_DIR" ]] || return 1
  for f in "$HYPR_DIR"/*.lua "$HYPR_DIR"/*.conf; do
    [[ -f "$f" ]] || continue
    case "$(basename "$f")" in dotz.lua|dotz.conf) continue ;; esac
    if grep -qF "$needle" "$f" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

write_hypr_lua() {
  local drop="$HYPR_DIR/dotz.lua"
  local main="$HYPR_DIR/hyprland.lua"
  local skipped_binds=() skipped_rules=()

  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] write $drop (rules + no_screen_share + binds=$BINDS_PRESET)${C_RST}"
    info "${C_DIM}[dry-run] wire fenced block in $main${C_RST}"
    return 0
  fi
  mkdir -p "$HYPR_DIR"
  if [[ -f "$drop" ]]; then tx_record_replace "$drop"; else tx_record_create "$drop"; fi

  {
    cat <<'LUA'
-- Generated by dotz/install.sh — edit freely or run dotz/uninstall.sh to remove.
local dotz_dir = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/quickshell/dotz"
local dotz_start = dotz_dir .. "/scripts/start-dotz.sh"
LUA

    if has_hypr_rule "dotz-no-anim"; then
      skipped_rules+=("dotz-no-anim")
      printf '\n-- SKIPPED (already defined in another Hyprland file): dotz-no-anim\n'
    else
      cat <<'LUA'

-- Disable double compositor animations on dotz layer surfaces
hl.layer_rule({
    name = "dotz-no-anim",
    match = { namespace = "^dotz-.*" },
    no_anim = true,
})
LUA
    fi

    if has_hypr_rule "dotz-rec-hidden"; then
      skipped_rules+=("dotz-rec-hidden")
      printf '\n-- SKIPPED (already defined in another Hyprland file): dotz-rec-hidden\n'
    else
      cat <<'LUA'

-- Keep recording HUD, countdown & flash invisible in screen shares / recordings
hl.layer_rule({
    name = "dotz-rec-hidden",
    match = { namespace = "^dotz-rec-.*" },
    no_screen_share = true,
})
LUA
    fi

    if has_hypr_rule "dotz-float-class"; then
      skipped_rules+=("dotz-float-class")
      printf '\n-- SKIPPED (already defined in another Hyprland file): dotz-float-class\n'
    else
      cat <<'LUA'

-- Float and center all detached dotz / Quickshell windows (Settings, Task Manager, etc.)
hl.window_rule({
    name = "dotz-float-class",
    match = { class = "^(org\\.quickshell|quickshell|qs)$" },
    float = true,
    center = true,
})
LUA
    fi

    if has_hypr_rule "dotz-float-title"; then
      skipped_rules+=("dotz-float-title")
      printf '\n-- SKIPPED (already defined in another Hyprland file): dotz-float-title\n'
    else
      cat <<'LUA'
hl.window_rule({
    name = "dotz-float-title",
    match = { title = "^(dotz Settings|Task Manager)$" },
    float = true,
    center = true,
})
LUA
    fi

    if [[ "$STARTUP_MODE" == "hyprland" ]]; then
      cat <<'LUA'

-- Autostart dotz when Hyprland loads (managed by Hyprland mode)
hl.on("config.reloaded", function()
    hl.exec_cmd("if ! pgrep -af '[q]uickshell/dotz' >/dev/null 2>&1; then " .. dotz_start .. " & fi")
end)
LUA
    fi

    if [[ "$BINDS_PRESET" != "none" ]]; then
      printf '\n-- Native zero-spawn Hyprland GlobalShortcuts (preset: %s)\n' "$BINDS_PRESET"
      local entry key sc fl desc conflict_hit c
      while IFS= read -r entry; do
        [[ -n "$entry" ]] || continue
        IFS='|' read -r key sc fl desc <<< "$entry"
        conflict_hit=0
        if [[ $FORCE_BINDS -eq 0 && ${#BIND_CONFLICTS[@]} -gt 0 ]]; then
          for c in "${BIND_CONFLICTS[@]}"; do
            [[ "$c" == "$key ($sc)" ]] && conflict_hit=1
          done
          if [[ $conflict_hit -eq 1 && ${#OVERRIDE_BINDS[@]} -gt 0 ]]; then
            local ovr
            for ovr in "${OVERRIDE_BINDS[@]}"; do
              [[ "$ovr" == "$key ($sc)" ]] && conflict_hit=0
            done
          fi
        fi
        if [[ $conflict_hit -eq 1 ]]; then
          printf -- '-- SKIPPED (conflict): hl.bind("%s", hl.dsp.global("%s"))\n' "$key" "$sc"
          skipped_binds+=("$key")
          continue
        fi
        if [[ "$fl" == "locked" ]]; then
          printf 'hl.bind("%s", hl.dsp.global("%s"), { locked = true })\n' "$key" "$sc"
        else
          printf 'hl.bind("%s", hl.dsp.global("%s"))\n' "$key" "$sc"
        fi
      done < <(get_preset_binds "$BINDS_PRESET")
    fi
  } > "$drop"

  if [[ -f "$main" ]]; then
    if ! grep -q ">>> dotz >>>" "$main"; then
      tx_record_replace "$main"
      cat >> "$main" <<'EOF'

-- >>> dotz >>>
pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/dotz.lua")
-- <<< dotz <<<
EOF
      ok "Wired fenced dotz loader into $main"
    else
      ok "$main already wired to dotz.lua"
    fi
  else
    tx_record_create "$main"
    cat > "$main" <<'EOF'
-- >>> dotz >>>
pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/dotz.lua")
-- <<< dotz <<<
EOF
    ok "Created $main with fenced dotz loader"
  fi
  ok "Wrote $drop (rules + no_screen_share + binds=$BINDS_PRESET)"
  if [[ ${#skipped_rules[@]} -gt 0 ]]; then
    info "Skipped ${#skipped_rules[@]} existing Hyprland rule(s): ${skipped_rules[*]} (kept your custom versions)"
  fi
  if [[ ${#skipped_binds[@]} -gt 0 ]]; then
    warn "Skipped ${#skipped_binds[@]} colliding bind(s): ${skipped_binds[*]} (use --force-binds to override)"
  fi
}

write_hypr_conf() {
  local drop="$HYPR_DIR/dotz.conf"
  local main="$HYPR_DIR/hyprland.conf"
  local skipped_binds=() skipped_rules=()

  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] write $drop (rules + no_screen_share + binds=$BINDS_PRESET)${C_RST}"
    info "${C_DIM}[dry-run] wire fenced source in $main${C_RST}"
    return 0
  fi
  mkdir -p "$HYPR_DIR"
  if [[ -f "$drop" ]]; then tx_record_replace "$drop"; else tx_record_create "$drop"; fi

  {
    cat <<'CONF'
# Generated by dotz/install.sh — edit freely or run dotz/uninstall.sh to remove.
$dotz_dir = ~/.config/quickshell/dotz
CONF
    if [[ "$STARTUP_MODE" == "hyprland" ]]; then
      echo 'exec-once = $dotz_dir/scripts/start-dotz.sh'
    fi
    if [[ $SYS_HYPR_MODERN -eq 1 ]]; then
      cat <<'CONF'

# Layer rules (modern Hyprland syntax)
layerrule = noanim, ^dotz-.*
layerrule = noscreenshare, ^dotz-rec-.*

# Float & center detached dotz windows
windowrulev2 = float, class:^(org\.quickshell|quickshell|qs)$
windowrulev2 = center, class:^(org\.quickshell|quickshell|qs)$
windowrulev2 = float, title:^(dotz Settings|Task Manager)$
windowrulev2 = center, title:^(dotz Settings|Task Manager)$
CONF
    else
      cat <<'CONF'

# Layer rules (legacy Hyprland syntax)
layerrule = noanim, ^dotz-.*

# Float & center detached dotz windows
windowrulev2 = float, class:^(org\.quickshell|quickshell|qs)$
windowrulev2 = center, class:^(org\.quickshell|quickshell|qs)$
windowrulev2 = float, title:^(dotz Settings|Task Manager)$
windowrulev2 = center, title:^(dotz Settings|Task Manager)$
CONF
    fi

    if [[ "$BINDS_PRESET" != "none" ]]; then
      printf '\n# Native zero-spawn Hyprland GlobalShortcuts (preset: %s)\n' "$BINDS_PRESET"
      local entry key sc fl desc conflict_hit c conf_key kw="bind"
      while IFS= read -r entry; do
        [[ -n "$entry" ]] || continue
        IFS='|' read -r key sc fl desc <<< "$entry"
        conflict_hit=0
        if [[ $FORCE_BINDS -eq 0 && ${#BIND_CONFLICTS[@]} -gt 0 ]]; then
          for c in "${BIND_CONFLICTS[@]}"; do
            [[ "$c" == "$key ($sc)" ]] && conflict_hit=1
          done
          if [[ $conflict_hit -eq 1 && ${#OVERRIDE_BINDS[@]} -gt 0 ]]; then
            local ovr
            for ovr in "${OVERRIDE_BINDS[@]}"; do
              [[ "$ovr" == "$key ($sc)" ]] && conflict_hit=0
            done
          fi
        fi
        # Split "MOD1 + MOD2 + KEY" -> "MOD1 MOD2, KEY"
        local parts=() mods="" kpart="" tok
        IFS='+' read -ra parts <<< "${key// /}"
        for (( idx=0; idx<${#parts[@]}; idx++ )); do
          tok="${parts[$idx]}"
          if (( idx == ${#parts[@]} - 1 )); then
            kpart="$tok"
          else
            mods+="${mods:+ }$tok"
          fi
        done
        conf_key="$mods, $kpart"
        kw="bind"
        [[ "$fl" == "locked" ]] && kw="bindl"
        if [[ $conflict_hit -eq 1 ]]; then
          printf '# SKIPPED (conflict): %s = %s, global, %s\n' "$kw" "$conf_key" "$sc"
          skipped_binds+=("$key")
          continue
        fi
        printf '%s = %s, global, %s\n' "$kw" "$conf_key" "$sc"
      done < <(get_preset_binds "$BINDS_PRESET")
    fi
  } > "$drop"

  if [[ -f "$main" ]]; then
    if ! grep -q ">>> dotz >>>" "$main"; then
      tx_record_replace "$main"
      cat >> "$main" <<'EOF'

# >>> dotz >>>
source = ~/.config/hypr/dotz.conf
# <<< dotz <<<
EOF
      ok "Wired fenced dotz source into $main"
    else
      ok "$main already wired to dotz.conf"
    fi
  else
    tx_record_create "$main"
    cat > "$main" <<'EOF'
# >>> dotz >>>
source = ~/.config/hypr/dotz.conf
# <<< dotz <<<
EOF
    ok "Created $main with fenced dotz source"
  fi
  ok "Wrote $drop (rules + no_screen_share + binds=$BINDS_PRESET)"
  if [[ ${#skipped_rules[@]} -gt 0 ]]; then
    info "Skipped ${#skipped_rules[@]} existing Hyprland rule(s): ${skipped_rules[*]} (kept your custom versions)"
  fi
  if [[ ${#skipped_binds[@]} -gt 0 ]]; then
    warn "Skipped ${#skipped_binds[@]} colliding bind(s): ${skipped_binds[*]}"
  fi
}

# ---------- Write systemd User Unit ----------
write_systemd_unit() {
  if [[ "$STARTUP_MODE" != "systemd" ]]; then
    return 0
  fi
  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] write $SERVICE_FILE and run systemctl --user daemon-reload && enable dotz.service${C_RST}"
    return 0
  fi
  mkdir -p "$SYSTEMD_USER_DIR"
  if [[ -f "$SERVICE_FILE" ]]; then tx_record_replace "$SERVICE_FILE"; else tx_record_create "$SERVICE_FILE"; fi
  cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=dotz Quickshell Desktop Shell
Documentation=file://${REPO_DIR}/README.md
After=graphical-session.target
PartOf=graphical-session.target
StartLimitIntervalSec=30
StartLimitBurst=5

[Service]
Type=simple
ExecStart="${TARGET_SHELL}/scripts/start-dotz.sh"
Restart=on-failure
RestartSec=1
KillMode=control-group
TimeoutStopSec=5
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=graphical-session.target
EOF
  if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload 2>/dev/null || warn "systemctl --user daemon-reload skipped (no user bus?)"
    systemctl --user enable dotz.service 2>/dev/null || warn "Could not enable dotz.service right now (run 'systemctl --user enable dotz.service' inside your session)."
  fi
  ok "Configured systemd user unit ($SERVICE_FILE)"
}

# ---------- Build Native C11 Helpers ----------
build_native_helpers() {
  local bscript="$SRC_SHELL/scripts/build-native.sh"
  [[ -f "$bscript" ]] || { warn "build-native.sh not found"; return 0; }
  chmod +x "$bscript" 2>/dev/null || true
  local args=()
  [[ $DO_REBUILD -eq 1 ]] && args+=("--rebuild")
  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] $bscript ${args[*]:-}${C_RST}"
    return 0
  fi
  run_with_spinner "Building native C11 helpers" "$bscript" "${args[@]}" || {
    warn "Some native C11 helpers failed to build (check output above or log)."
    return 1
  }
}

# ---------- Theme Engine Wiring Assistant ----------
theme_engine_assistant() {
  local tbin="$SRC_SHELL/scripts/theme-engine/dotz-theme"
  [[ -x "$tbin" ]] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  local doc_json tx_file=""
  doc_json="$("$tbin" doctor 2>/dev/null || true)"
  [[ -n "$doc_json" ]] || return 0
  if [[ $DO_WIRE_APPS -eq 1 && $DRY_RUN -eq 0 ]]; then
    tx_file="$(mktemp -t dotz-wire-XXXXXX.list)"
  fi
  python3 - "$doc_json" "$DO_WIRE_APPS" "$DRY_RUN" "$tx_file" <<'PY'
import json, os, sys
raw, wire_s, dry_s, tx_file = sys.argv[1:5]
wire = (wire_s == "1")
dry = (dry_s == "1")
try:
    d = json.loads(raw)
except Exception:
    sys.exit(0)
targets = d.get("targets") or []
needs = [t for t in targets if t.get("state") in ("unavailable", "staged") and t.get("hint")]
if not needs:
    print("  ✔ Theme Engine targets are all active/wired.")
    sys.exit(0)
print(f"  • Optional Theme Engine wiring hints ({len(needs)} target(s)):")
for t in needs[:8]:
    print(f"    - {t.get('id'):10s} [{t.get('state')}] {t.get('hint')}")
if wire and not dry:
    # Only apply safe fenced 1-line includes to files that already exist
    home = os.path.expanduser("~")
    xcfg = os.environ.get("XDG_CONFIG_HOME", os.path.join(home, ".config"))
    wired = []
    candidates = [
        (os.path.join(home, ".zshrc"), "source ~/.config/zsh/dotz-theme.zsh", "# >>> dotz-theme >>>", "# <<< dotz-theme <<<"),
        (os.path.join(xcfg, "alacritty", "alacritty.toml"), 'general.import = ["~/.config/alacritty/dotz.toml"]', "# >>> dotz-theme >>>", "# <<< dotz-theme <<<"),
        (os.path.join(xcfg, "foot", "foot.ini"), "include=~/.config/foot/dotz.ini", "# >>> dotz-theme >>>", "# <<< dotz-theme <<<"),
        (os.path.join(xcfg, "tmux", "tmux.conf"), "source-file ~/.config/tmux/dotz-theme.conf", "# >>> dotz-theme >>>", "# <<< dotz-theme <<<"),
        (os.path.join(xcfg, "rofi", "config.rasi"), '@import "~/.config/rofi/dotz-theme.rasi"', "/* >>> dotz-theme >>> */", "/* <<< dotz-theme <<< */"),
    ]
    tx_rows = []
    for path, line, m1, m2 in candidates:
        if not os.path.isfile(path):
            continue
        txt = open(path, encoding="utf-8", errors="ignore").read()
        if "dotz-theme" in txt or "dotz.toml" in txt or "dotz.ini" in txt:
            continue
        bak = path + ".dotz-bak"
        with open(bak, "w", encoding="utf-8") as bf:
            bf.write(txt)
        with open(path, "a", encoding="utf-8") as fh:
            fh.write(f"\n{m1}\n{line}\n{m2}\n")
        tx_rows.append(f"{path}\t{bak}")
        wired.append(os.path.basename(path))
    if tx_file and tx_rows:
        with open(tx_file, "w", encoding="utf-8") as tf:
            tf.write("\n".join(tx_rows) + "\n")
    if wired:
        print(f"  ✔ Wired (with .dotz-bak, rollback-tracked): {', '.join(wired)}")
PY
  if [[ -n "$tx_file" && -f "$tx_file" ]]; then
    local wf wbak
    while IFS=$'\t' read -r wf wbak; do
      [[ -n "$wf" && -n "$wbak" ]] || continue
      TX_UNDO+=("restore:${wf}:${wbak}")
    done < "$tx_file"
    rm -f "$tx_file"
  fi
}

# ---------- Verification / Doctor ----------
run_self_checks() {
  local pass=0 fail_n=0
  local db="$SRC_SHELL/scripts/dotz-discover/dotz-discover"
  local vb="$SRC_SHELL/scripts/dotz-vault/dotz-vault"
  local tb="$SRC_SHELL/scripts/theme-engine/dotz-theme"

  local r_themes="skip" r_plugins="skip" r_colors="skip" r_man="skip" r_vault="skip" r_hypr="skip"

  if [[ -x "$db" ]]; then
    if "$db" themes "$SRC_SHELL/colors" "$DOTZ_CFG_DIR/colors" >/dev/null 2>&1; then
      r_themes="ok"; pass=$((pass+1)); ok "dotz-discover themes"
    else r_themes="fail"; fail_n=$((fail_n+1)); fail "dotz-discover themes"; fi

    if "$db" plugins "$SRC_SHELL/plugins" "$DOTZ_CFG_DIR/plugins" >/dev/null 2>&1; then
      r_plugins="ok"; pass=$((pass+1)); ok "dotz-discover plugins"
    else r_plugins="fail"; fail_n=$((fail_n+1)); fail "dotz-discover plugins"; fi

    if "$db" audit-colors "$SRC_SHELL/colors" >/dev/null 2>&1; then
      r_colors="ok"; pass=$((pass+1)); ok "WCAG >= 4.5:1 pure color palettes (${#THEME_IDS[@]} checked)"
    else r_colors="fail"; fail_n=$((fail_n+1)); fail "audit-colors failed"; fi

    if "$db" validate-manifests "$SRC_SHELL/plugins" >/dev/null 2>&1; then
      r_man="ok"; pass=$((pass+1)); ok "Plugin manifests valid (${#SKIN_IDS[@]} UI skins)"
    else r_man="fail"; fail_n=$((fail_n+1)); fail "validate-manifests failed"; fi
  else
    warn "dotz-discover binary missing — run ./install.sh --repair"
  fi

  if [[ -x "$vb" ]]; then
    if "$vb" status >/dev/null 2>&1; then
      r_vault="ok"; pass=$((pass+1)); ok "dotz-vault (Argon2id + XChaCha20-Poly1305) ready"
    else r_vault="fail"; fail_n=$((fail_n+1)); fail "dotz-vault status failed"; fi
  fi

  if [[ -x "$tb" ]]; then
    if "$tb" doctor >/dev/null 2>&1; then
      ok "dotz-theme doctor OK"
    else warn "dotz-theme doctor returned nonzero"; fi
  fi

  if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    if hyprctl version >/dev/null 2>&1; then
      local cerrs
      cerrs="$(hyprctl configerrors 2>/dev/null || true)"
      if [[ -z "$cerrs" ]]; then
        r_hypr="ok"; ok "hyprctl configerrors: clean"
      else
        r_hypr="warn"; warn "hyprctl configerrors: $cerrs"
      fi
    else
      r_hypr="skip"; info "Hyprland socket unreachable — skipped live configerrors check"
    fi
  fi

  if [[ $JSON_OUT -eq 1 ]]; then
    printf '{"ok":%s,"passed":%d,"failed":%d,"themes":"%s","plugins":"%s","auditColors":"%s","manifests":"%s","vault":"%s","hyprConfig":"%s"}\n' \
      "$( [[ $fail_n -eq 0 ]] && echo true || echo false )" "$pass" "$fail_n" \
      "$r_themes" "$r_plugins" "$r_colors" "$r_man" "$r_vault" "$r_hypr"
  fi
  [[ $fail_n -eq 0 ]]
}

emit_doctor_json() {
  local conflicts_json="[" first=1 c
  for c in "${RUNNING_CONFLICTS[@]:-}"; do
    [[ -n "$c" ]] || continue
    [[ $first -eq 0 ]] && conflicts_json+=","
    conflicts_json+="\"$(json_esc "$c")\""
    first=0
  done
  conflicts_json+="]"
  local bconf_json="["
  first=1
  for c in "${BIND_CONFLICTS[@]:-}"; do
    [[ -n "$c" ]] || continue
    [[ $first -eq 0 ]] && bconf_json+=","
    bconf_json+="\"$(json_esc "$c")\""
    first=0
  done
  bconf_json+="]"
  local miss_json="["
  first=1
  for c in "${MISSING_IDS[@]:-}"; do
    [[ -n "$c" ]] || continue
    [[ $first -eq 0 ]] && miss_json+=","
    miss_json+="\"$(json_esc "$c")\""
    first=0
  done
  miss_json+="]"

  printf '{\n'
  printf '  "action": "%s",\n' "$(json_esc "$ACTION")"
  printf '  "dryRun": %s,\n' "$( [[ $DRY_RUN -eq 1 ]] && echo true || echo false )"
  printf '  "system": {"distro":"%s","kernel":"%s","arch":"%s","pkgMgr":"%s","aurHelper":"%s","immutable":%s},\n' \
    "$(json_esc "$SYS_DISTRO")" "$(json_esc "$SYS_KERNEL")" "$(json_esc "$SYS_ARCH")" \
    "$(json_esc "$SYS_PKG_MGR")" "$(json_esc "$SYS_AUR_HELPER")" "$( [[ $SYS_IMMUTABLE -eq 1 ]] && echo true || echo false )"
  printf '  "hardware": {"cpu":"%s","cores":%d,"ramMb":%d,"ramAvailMb":%d,"gpu":"%s","vramMb":%d,"recommendEco":%s},\n' \
    "$(json_esc "$SYS_CPU")" "$SYS_CORES" "$SYS_RAM_MB" "$SYS_RAM_AVAIL_MB" \
    "$(json_esc "$SYS_GPU")" "$SYS_VRAM_MB" "$( [[ $RECOMMEND_ECO -eq 1 ]] && echo true || echo false )"
  printf '  "desktop": {"session":"%s","hyprland":"%s","hyprMode":"%s","quickshell":"%s","pam":"%s","qtAbiWarn":"%s"},\n' \
    "$(json_esc "$SYS_SESSION")" "$(json_esc "$SYS_HYPR_VER")" "$(json_esc "$HYPR_MODE")" \
    "$(json_esc "$SYS_QS_VER")" "$(json_esc "$SYS_PAM_SVC")" "$(json_esc "$SYS_QT_ABI_WARN")"
  printf '  "existing": {"installed":%s,"mode":"%s","service":%s,"bootFailures":%d,"backup":"%s"},\n' \
    "$( [[ $EXISTING_INSTALL -eq 1 ]] && echo true || echo false )" "$(json_esc "$EXISTING_MODE")" \
    "$( [[ $EXISTING_SERVICE -eq 1 ]] && echo true || echo false )" "$EXISTING_BOOT_FAILS" "$(json_esc "$EXISTING_BACKUP")"
  printf '  "plan": {"mode":"%s","profile":"%s","skin":"%s","theme":"%s","binds":"%s","startup":"%s","lowVram":%s,"themesAvailable":%d,"skinsAvailable":%d},\n' \
    "$(json_esc "$MODE")" "$(json_esc "$PROFILE")" "$(json_esc "$INIT_SKIN")" "$(json_esc "$INIT_THEME")" \
    "$(json_esc "$BINDS_PRESET")" "$(json_esc "$STARTUP_MODE")" "$( [[ $LOW_VRAM -eq 1 ]] && echo true || echo false )" \
    "${#THEME_IDS[@]}" "${#SKIN_IDS[@]}"
  printf '  "missingDeps": %s,\n' "$miss_json"
  printf '  "runningConflicts": %s,\n' "$conflicts_json"
  printf '  "bindConflicts": %s\n' "$bconf_json"
  printf '}\n'
}

# ---------- Launch & 2.5s Health Check ----------
launch_and_check() {
  [[ $DO_LAUNCH -eq 1 && $DRY_RUN -eq 0 ]] || return 0
  if ! command -v qs >/dev/null 2>&1; then
    warn "Cannot launch: 'qs' (Quickshell) not found in PATH."
    return 0
  fi
  if [[ ${#STOP_CONFLICTS[@]} -gt 0 ]]; then
    local dc
    for dc in "${STOP_CONFLICTS[@]}"; do
      pkill -x "$dc" 2>/dev/null && ok "Stopped competing daemon: $dc" || true
    done
  fi
  info "Launching dotz and running 2.5s startup health check..."
  if [[ "$STARTUP_MODE" == "systemd" ]] && command -v systemctl >/dev/null 2>&1 && [[ -f "$SERVICE_FILE" ]]; then
    stop_dotz_processes
    systemctl --user restart dotz.service 2>/dev/null || nohup "$TARGET_SHELL/scripts/start-dotz.sh" >/dev/null 2>&1 &
  else
    stop_dotz_processes
    nohup "$TARGET_SHELL/scripts/start-dotz.sh" >/dev/null 2>&1 &
  fi
  sleep 2.5
  local alive=""
  alive="$(dotz_running_pids | head -n1 || true)"
  if [[ -n "$alive" ]]; then
    ok "dotz is alive (PID $alive)"
  else
    fail "dotz exited during startup!"
    return 1
  fi
  local latest_log=""
  for f in "/run/user/${UID:-$(id -u)}/quickshell/by-id/"*/log.log; do
    [[ -r "$f" ]] || continue
    if [[ -z "$latest_log" || "$f" -nt "$latest_log" ]]; then latest_log="$f"; fi
  done
  if [[ -n "$latest_log" ]]; then
    local bad
    bad="$(grep -iE 'fatal|critical|error:|typeerror|referenceerror' "$latest_log" 2>/dev/null | head -n 5 || true)"
    if [[ -n "$bad" ]]; then
      warn "Startup log notices ($latest_log):"
      printf '%s\n' "$bad" | sed 's/^/      /'
    else
      ok "Startup log clean ($latest_log)"
    fi
  fi
}

# ---------- Stage Clear Summary ----------
print_stage_clear() {
  [[ $JSON_OUT -eq 1 ]] && return 0
  local cols w
  cols="$(term_cols)"
  w=70
  (( cols - 4 < w )) && w=$(( cols - 4 ))
  echo ""
  box_top "$w"
  box_line "$w" "${C_GOLD}${ICO_OK}  STAGE CLEAR!  dotz is installed and ready!  ${ICO_OK}${C_RST}"
  box_mid "$w"
  box_line "$w" "${C_BOLD}Mode / Profile:${C_RST}  ${C_CYAN}${MODE}${C_RST} • ${C_CYAN}${PROFILE}${C_RST}$( [[ $LOW_VRAM -eq 1 ]] && echo " [low-vram]" )"
  box_line "$w" "${C_BOLD}Skin / Theme:${C_RST}    ${C_GOLD}${INIT_SKIN:-current}${C_RST} • ${C_GOLD}${INIT_THEME:-current}${C_RST}"
  box_line "$w" "${C_BOLD}Integration:${C_RST}     Hyprland=${HYPR_MODE} (binds=${BINDS_PRESET}) • Startup=${STARTUP_MODE}"
  if [[ "$BINDS_PRESET" != "none" ]]; then
    box_line "$w" "${C_BOLD}Shortcuts:${C_RST}       SUPER+A Spotlight • SUPER+V Clipboard • SUPER+L Lock"
    [[ "$BINDS_PRESET" == "full" ]] && box_line "$w" "                 SUPER+; Emoji • SUPER+SHIFT+E Edit • CTRL+SHIFT+Esc Tasks"
  fi
  box_mid "$w"
  if [[ "$STARTUP_MODE" == "systemd" ]]; then
    box_line "$w" "${C_BOLD}Restart / Logs:${C_RST}  systemctl --user restart dotz.service"
    box_line "$w" "                 journalctl --user -u dotz.service -f"
  else
    box_line "$w" "${C_BOLD}Start / Reload:${C_RST}  $TARGET_SHELL/scripts/start-dotz.sh"
  fi
  [[ "$HYPR_MODE" != "none" ]] && box_line "$w" "${C_BOLD}Reload Hyprland:${C_RST} hyprctl reload"
  box_line "$w" "${C_BOLD}Diagnostics:${C_RST}     ./install.sh --doctor  •  scripts/dotz-diag.sh"
  [[ $BACKED_UP -eq 1 ]] && box_line "$w" "${C_BOLD}Backup Saved:${C_RST}    ${C_CYAN}${BACKUP_DIR}${C_RST}"
  [[ -n "$TX_LOG_FILE" ]] && box_line "$w" "${C_BOLD}Install Log:${C_RST}     ${C_DIM}${TX_LOG_FILE}${C_RST}"
  box_line "$w" "${C_BOLD}Uninstall:${C_RST}       ${C_CYAN}${REPO_DIR}/uninstall.sh${C_RST}"
  box_bot "$w"
  echo ""
}

# ---------- Main Execution Flow ----------
probe_system
resolve_effective_hypr_mode
resolve_effective_startup
scan_bind_conflicts "$BINDS_PRESET"
resolve_packs_from_spec "$DEPS_SPEC"
collect_missing_deps

# Handle read-only / utility actions immediately
case "$ACTION" in
  doctor)
    if [[ $JSON_OUT -eq 1 ]]; then
      emit_doctor_json
      exit 0
    fi
    print_banner
    render_preflight
    section_hdr 1 1 "Doctor Self-Checks (read-only)"
    run_self_checks || true
    exit 0 ;;
  verify)
    if [[ $JSON_OUT -eq 0 ]]; then
      print_banner
      section_hdr 1 1 "Verification Gates"
    fi
    run_self_checks
    exit $? ;;
  export)
    acquire_lock
    db="$SRC_SHELL/scripts/dotz-discover/dotz-discover"
    [[ -x "$db" ]] || { echo "Error: dotz-discover binary missing — run ./install.sh --repair first." >&2; exit 1; }
    if [[ $DRY_RUN -eq 1 ]]; then
      info "[dry-run] $db export-state $STATE_FILE"
    else
      "$db" export-state "$STATE_FILE"
      chmod 0600 "$STATE_FILE" 2>/dev/null || true
      ok "Exported dotz state to $STATE_FILE (0600)"
    fi
    exit 0 ;;
  import)
    acquire_lock
    db="$SRC_SHELL/scripts/dotz-discover/dotz-discover"
    [[ -x "$db" ]] || { echo "Error: dotz-discover binary missing — run ./install.sh --repair first." >&2; exit 1; }
    [[ -f "$STATE_FILE" ]] || { echo "Error: state file not found: $STATE_FILE" >&2; exit 1; }
    if [[ $DRY_RUN -eq 1 ]]; then
      info "[dry-run] $db import-state $STATE_FILE"
    else
      "$db" import-state "$STATE_FILE"
      ok "Imported dotz state from $STATE_FILE"
    fi
    exit 0 ;;
esac

# Interactive wizard if applicable
if [[ $USE_TUI -eq 1 ]]; then
  run_interactive_wizard
  if [[ "$ACTION" == "doctor" ]]; then
    print_banner
    render_preflight
    section_hdr 1 1 "Doctor Self-Checks (read-only)"
    run_self_checks || true
    exit 0
  fi
  resolve_effective_hypr_mode
  resolve_effective_startup
  scan_bind_conflicts "$BINDS_PRESET"
fi

# Dry-run JSON output
if [[ $DRY_RUN -eq 1 && $JSON_OUT -eq 1 ]]; then
  emit_doctor_json
  exit 0
fi

acquire_lock
init_log_file
if [[ $DRY_RUN -eq 0 ]]; then
  TX_BACKUP_TMP="$(mktemp -d -t dotz-tx-XXXXXX)"
  TX_ACTIVE=1
fi

print_banner
render_preflight

# Fast --update / --repair paths
if [[ "$ACTION" == "update" || "$ACTION" == "repair" ]]; then
  total=4
  section_hdr 1 "$total" "Fixing Permissions & Boot Guard"
  run_cmd chmod +x "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh" 2>/dev/null || true
  if [[ $DRY_RUN -eq 0 ]]; then
    find "$SRC_SHELL/scripts" -maxdepth 2 \( -name "*.sh" -o -name "*.py" \) -exec chmod +x {} + 2>/dev/null || true
  fi
  if [[ "$ACTION" == "repair" && -f "$BOOT_GUARD" ]]; then
    run_cmd rm -f "$BOOT_GUARD"
    ok "Cleared boot-guard.json crash counter"
  fi
  [[ "$ACTION" == "repair" ]] && DO_REBUILD=1

  section_hdr 2 "$total" "Building Native C11 Helpers"
  build_native_helpers || true

  section_hdr 3 "$total" "Refreshing Shell & Integrations"
  if [[ "$ACTION" == "repair" ]]; then
    if [[ "$HYPR_MODE" == "lua" ]]; then write_hypr_lua
    elif [[ "$HYPR_MODE" == "conf" ]]; then write_hypr_conf; fi
    write_systemd_unit
  else
    ok "Existing install intact (mode=${EXISTING_MODE:-$MODE})"
  fi

  section_hdr 4 "$total" "Self-Checks"
  run_self_checks || true
  TX_ACTIVE=0
  launch_and_check || true
  print_stage_clear
  exit 0
fi

# Full install / reconfigure
TOTAL_ACTS=6

# ACT 1: Dependencies
section_hdr 1 "$TOTAL_ACTS" "Dependencies"
if [[ "$DEPS_SPEC" == "none" ]]; then
  warn "Skipped dependency install (--skip-deps)."
else
  install_deps
fi

# ACT 2: Timestamped Backup
section_hdr 2 "$TOTAL_ACTS" "Safe Timestamped Backup"
ensure_unique_backup_dir
if [[ $DO_BACKUP -eq 0 ]]; then
  warn "Backup skipped (--no-backup)."
else
  if [[ $EXISTING_INSTALL -eq 0 ]]; then
    backup_path "$TARGET_SHELL"
    [[ -f "$HYPR_DIR/hyprland.lua" ]]  && ! grep -q ">>> dotz >>>" "$HYPR_DIR/hyprland.lua"  && backup_path "$HYPR_DIR/hyprland.lua"
    [[ -f "$HYPR_DIR/hyprland.conf" ]] && ! grep -q ">>> dotz >>>" "$HYPR_DIR/hyprland.conf" && backup_path "$HYPR_DIR/hyprland.conf"
  else
    info "Existing dotz install detected — preserving original pre-dotz backup."
  fi
  [[ -f "$DOTZ_CFG_DIR/config.json" ]] && backup_path "$DOTZ_CFG_DIR/config.json"
  [[ -f "$SERVICE_FILE" ]] && backup_path "$SERVICE_FILE"
  [[ $BACKED_UP -eq 0 ]] && ok "Fresh install — nothing needed backing up."
fi

# ACT 3: Shell Install + Permissions + Native C11 Build
section_hdr 3 "$TOTAL_ACTS" "Installing Shell & Compiling Native C11 Helpers"
if [[ $DRY_RUN -eq 1 ]]; then
  info "${C_DIM}[dry-run] chmod +x install.sh uninstall.sh scripts/*.{sh,py}${C_RST}"
  info "${C_DIM}[dry-run] install ($MODE): $SRC_SHELL -> $TARGET_SHELL${C_RST}"
else
  mkdir -p "$XDG_CONFIG_HOME/quickshell" "$DOTZ_CFG_DIR" "$DOTZ_DATA_DIR" "$DOTZ_CACHE_DIR" "$DOTZ_STATE_DIR"
  chmod +x "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh" 2>/dev/null || true
  find "$SRC_SHELL/scripts" -maxdepth 2 \( -name "*.sh" -o -name "*.py" \) -exec chmod +x {} + 2>/dev/null || true
  if [[ -e "$TARGET_SHELL" || -L "$TARGET_SHELL" ]]; then
    tx_record_replace "$TARGET_SHELL"
    rm -rf "$TARGET_SHELL"
  else
    tx_record_create "$TARGET_SHELL"
  fi
  if [[ "$MODE" == "link" ]]; then
    ln -s "$SRC_SHELL" "$TARGET_SHELL"
    ok "Linked $TARGET_SHELL -> $SRC_SHELL"
  else
    cp -a "$SRC_SHELL" "$TARGET_SHELL"
    find "$TARGET_SHELL" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
    ok "Copied dotz shell to $TARGET_SHELL"
  fi
fi

merge_config_json
build_native_helpers || true
write_manifest

# ACT 4: Hyprland + systemd Integration
section_hdr 4 "$TOTAL_ACTS" "Compositor & Startup Integration"
case "$HYPR_MODE" in
  lua)  write_hypr_lua ;;
  conf) write_hypr_conf ;;
  none) warn "Skipped Hyprland integration (--hypr-mode none)." ;;
esac
write_systemd_unit
if [[ "$STARTUP_MODE" == "manual" ]]; then
  info "Manual startup selected — launch anytime with $TARGET_SHELL/scripts/start-dotz.sh"
fi

# ACT 5: Optional AI Depth Venv & Theme Engine Wiring Hints
section_hdr 5 "$TOTAL_ACTS" "Optional Extras & Theme Engine Wiring"
if [[ $DO_DEPTH_AI -eq 1 ]]; then
  if [[ -x "$DEPTH_VENV/bin/python" ]]; then
    ok "AI cutout venv already exists at $DEPTH_VENV"
  elif [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] create rembg venv at $DEPTH_VENV (~1.2 GB)${C_RST}"
  else
    run_with_spinner "Creating Python venv for AI cutouts" python3 -m venv "$DEPTH_VENV"
    run_with_spinner "Installing rembg[cpu,cli]" "$DEPTH_VENV/bin/pip" install --upgrade pip "rembg[cpu,cli]"
  fi
else
  info "AI cutout venv skipped (fast native flood-fill works out of the box; add with --depth-ai)."
fi
theme_engine_assistant || true

# ACT 6: Self-Checks & Stage Clear
section_hdr 6 "$TOTAL_ACTS" "Verification & Stage Clear"
if [[ $DRY_RUN -eq 1 ]]; then
  info "${C_DIM}[dry-run] would run dotz-discover / dotz-vault / dotz-theme / hyprctl configerrors checks${C_RST}"
else
  run_self_checks || true
fi

TX_ACTIVE=0
launch_and_check || true
print_stage_clear
