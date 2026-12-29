#!/usr/bin/env bash
# ==============================================================================
#  dotz — Clean, Reversible Uninstaller, Backup Restorer & Maintenance Tool
#  Pure Bash (zero gum/fzf/dialog/jq/bc deps) • Scoped Shutdown • Atomic Restore
# ==============================================================================
set -Eeuo pipefail

# ---------- Bash version guard ----------
if [[ -z "${BASH_VERSINFO:-}" || "${BASH_VERSINFO[0]}" -lt 4 ]]; then
  echo "Error: dotz uninstaller requires Bash 4.0 or newer (found: ${BASH_VERSION:-unknown})." >&2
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
THEME_SNAPSHOT="$DOTZ_STATE_DIR/theme-snapshot"
DEPTH_VENV="$DOTZ_DATA_DIR/depth-venv"

# ---------- Defaults / Flags ----------
LIST_BACKUPS=0
RESTORE_DIR=""
NO_RESTORE=0
ROLLBACK_THEME=0
EXPORT_FILE=""
PURGE_DATA=0
PURGE_CACHE=0
ONLY_CACHE=0
REMOVE_VENV=0
REMOVE_BINARIES=0
RESET_BOOT_GUARD=0
KEEP_HYPR=0
KEEP_SYSTEMD=0
DRY_RUN=0
PLAIN_MODE=0
NO_COLOR_FLAG=0
ASCII_MODE=0
ALLOW_ROOT=0
ASSUME_YES=0

usage() {
  cat <<'EOF'
dotz Uninstaller — Cleanly remove dotz, roll back theme changes, and restore backups

Usage: ./uninstall.sh [OPTIONS]

Options:
  --list-backups             Show detailed table of backups and exit
  --restore <path>           Restore files from a specific backup folder
  --no-restore               Skip restoring backups
  --rollback-theme           Run dotz-theme rollback before removing dotz
  --export-before-purge <f>  Save personal JSON state (0600) before purging data
  --purge-data               Remove all dotz config, data, cache, state, and AI venv
  --purge-cache              Remove ~/.cache/dotz
  --only-cache               Clear dotz caches and exit without uninstalling
  --remove-venv              Remove ~/.local/share/dotz/depth-venv only
  --remove-binaries          Delete compiled C11 binaries inside repo/scripts
  --reset-boot-guard         Clear boot-guard.json crash counter and exit
  --keep-hypr                Leave Hyprland integration untouched
  --keep-systemd             Leave dotz.service untouched
  --dry-run                  Simulate everything with zero modifications
  --plain                    Linear CLI output (no alternate screen / cursor control)
  --no-color                 Disable ANSI colors
  --ascii                    Use pure ASCII borders instead of Unicode box-drawing
  --allow-root               Allow running as root (normally refused)
  -y, --yes                  Skip confirmation prompts
  -h, --help                 Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --list-backups) LIST_BACKUPS=1 ;;
    --restore)
      [[ $# -ge 2 ]] || { echo "Error: --restore requires a path" >&2; exit 1; }
      RESTORE_DIR="$2"; shift ;;
    --no-restore)   NO_RESTORE=1 ;;
    --rollback-theme) ROLLBACK_THEME=1 ;;
    --export-before-purge)
      [[ $# -ge 2 ]] || { echo "Error: --export-before-purge requires a file path" >&2; exit 1; }
      EXPORT_FILE="$2"; shift ;;
    --purge-data)   PURGE_DATA=1 ;;
    --purge-cache)  PURGE_CACHE=1 ;;
    --only-cache)   ONLY_CACHE=1 ;;
    --remove-venv)  REMOVE_VENV=1 ;;
    --remove-binaries) REMOVE_BINARIES=1 ;;
    --reset-boot-guard) RESET_BOOT_GUARD=1 ;;
    --keep-hypr)    KEEP_HYPR=1 ;;
    --keep-systemd) KEEP_SYSTEMD=1 ;;
    --dry-run)      DRY_RUN=1 ;;
    --plain)        PLAIN_MODE=1 ;;
    --no-color)     NO_COLOR_FLAG=1 ;;
    --ascii)        ASCII_MODE=1 ;;
    --allow-root)   ALLOW_ROOT=1 ;;
    -y|--yes)       ASSUME_YES=1 ;;
    -h|--help)      usage; exit 0 ;;
    *)
      echo "Unknown option: $1 (try --help)" >&2
      exit 1 ;;
  esac
  shift
done

# ---------- Root safety guard ----------
if [[ $EUID -eq 0 && $ALLOW_ROOT -eq 0 ]]; then
  echo "Error: Refusing to run dotz uninstaller as root (pass --allow-root to override)." >&2
  exit 1
fi

# ---------- Color, Box-Drawing & Terminal Safety ----------
USE_TUI=0
if [[ -t 0 && -t 1 && $ASSUME_YES -eq 0 && $PLAIN_MODE -eq 0 && $DRY_RUN -eq 0 ]]; then
  USE_TUI=1
fi

TERM_COLOR_TIER=0
if [[ -t 1 && -z "${NO_COLOR:-}" && $NO_COLOR_FLAG -eq 0 ]]; then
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
  C_BG_SEL=$'\033[48;2;32;48;96m'
  C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'; C_RST=$'\033[0m'
elif [[ $TERM_COLOR_TIER -eq 2 ]]; then
  C_GOLD=$'\033[1;38;5;221m'; C_BLUE=$'\033[1;38;5;69m'; C_CYAN=$'\033[1;38;5;81m'
  C_RED=$'\033[1;38;5;203m'; C_GREEN=$'\033[1;38;5;77m'; C_BG_SEL=$'\033[48;5;24m'
  C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'; C_RST=$'\033[0m'
elif [[ $TERM_COLOR_TIER -eq 1 ]]; then
  C_GOLD=$'\033[1;33m'; C_BLUE=$'\033[1;34m'; C_CYAN=$'\033[1;36m'
  C_RED=$'\033[1;31m'; C_GREEN=$'\033[1;32m'; C_BG_SEL=$'\033[7m'
  C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'; C_RST=$'\033[0m'
else
  C_GOLD=""; C_BLUE=""; C_CYAN=""; C_RED=""; C_GREEN=""; C_BG_SEL=""; C_DIM=""; C_BOLD=""; C_RST=""
fi

USE_UNICODE=1
if [[ $ASCII_MODE -eq 1 || "${TERM:-}" == "linux" || "${TERM:-}" == "dumb" ]]; then
  USE_UNICODE=0
else
  case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
    *UTF-8*|*utf8*|*UTF8*|*utf-8*|"") USE_UNICODE=1 ;;
    *) USE_UNICODE=0 ;;
  esac
fi

if [[ $USE_UNICODE -eq 1 ]]; then
  BX_TL="╭"; BX_TR="╮"; BX_BL="╰"; BX_BR="╯"; BX_H="─"; BX_V="│"; BX_ML="├"; BX_MR="┤"
  ICO_OK="✔"; ICO_WARN="!"; ICO_ERR="✖"; ICO_INFO="•"; ICO_ASK="?"
  ICO_SEL="▸"; ICO_CHK_ON="◉"; ICO_CHK_OFF="○"
else
  BX_TL="+"; BX_TR="+"; BX_BL="+"; BX_BR="+"; BX_H="-"; BX_V="|"; BX_ML="+"; BX_MR="+"
  ICO_OK="+"; ICO_WARN="!"; ICO_ERR="x"; ICO_INFO="*"; ICO_ASK="?"
  ICO_SEL=">"; ICO_CHK_ON="[x]"; ICO_CHK_OFF="[ ]"
fi

IN_ALT_SCREEN=0
CURSOR_HIDDEN=0
SAVED_STTY=""
LOCK_FD=""

cleanup_terminal() {
  [[ $CURSOR_HIDDEN -eq 1 ]] && { printf '\033[?25h' 2>/dev/null || true; CURSOR_HIDDEN=0; }
  [[ $IN_ALT_SCREEN -eq 1 ]] && { printf '\033[?1049l' 2>/dev/null || true; IN_ALT_SCREEN=0; }
  [[ -n "$SAVED_STTY" && -t 0 ]] && { stty "$SAVED_STTY" 2>/dev/null || true; SAVED_STTY=""; }
  return 0
}
trap cleanup_terminal EXIT
trap 'cleanup_terminal; echo ""; echo "  Interrupted." >&2; exit 130' INT TERM

acquire_lock() {
  [[ $DRY_RUN -eq 1 || $LIST_BACKUPS -eq 1 ]] && return 0
  command -v flock >/dev/null 2>&1 || return 0
  local lock_file="${XDG_RUNTIME_DIR:-/tmp}/dotz-installer.lock"
  exec {LOCK_FD}>"$lock_file" || return 0
  if ! flock -n "$LOCK_FD"; then
    echo "Error: Another dotz installer/uninstaller instance is running ($lock_file)." >&2
    exit 1
  fi
}

ok()   { echo "  ${C_GREEN}${ICO_OK}${C_RST} $*"; }
warn() { echo "  ${C_GOLD}${ICO_WARN}${C_RST} $*"; }
info() { echo "  ${C_BLUE}${ICO_INFO}${C_RST} $*"; }

run_cmd() {
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "  ${C_DIM}[dry-run] $*${C_RST}"
    return 0
  fi
  "$@"
}

confirm_prompt() {
  local prompt="$1" default="${2:-n}"
  if [[ $ASSUME_YES -eq 1 ]]; then
    [[ "$default" == "y" ]]
    return $?
  fi
  local hint="[y/N]"; [[ "$default" == "y" ]] && hint="[Y/n]"
  local ans=""
  read -r -p "  ${C_GOLD}${ICO_ASK}${C_RST} ${prompt} ${C_DIM}${hint}${C_RST} " ans || ans=""
  ans="${ans:-$default}"
  [[ "$ans" =~ ^[Yy] ]]
}

repeat_ch() {
  local ch="$1" count="$2" out="" i
  for ((i = 0; i < count; i++)); do out+="$ch"; done
  printf '%s' "$out"
}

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

strip_ansi() {
  local s="$1" esc=$'\033'
  while [[ "$s" == *"${esc}["* ]]; do
    local before="${s%%"${esc}["*}"
    local rest="${s#*"${esc}["}"
    if [[ "$rest" =~ ^[0-9\;]*[A-Za-z](.*)$ ]]; then
      s="${before}${BASH_REMATCH[1]}"
    else
      break
    fi
  done
  printf '%s' "$s"
}

vis_len() {
  local plain
  plain="$(strip_ansi "$1")"
  printf '%d' "${#plain}"
}

pad_vis() {
  local txt="$1" target="$2" len pad
  len="$(vis_len "$txt")"
  pad=$(( target - len ))
  printf '%s' "$txt"
  (( pad > 0 )) && repeat_ch " " "$pad"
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

box_top() { local w="$1" col="${2:-$C_RED}"; printf '  %s%s%s%s%s\n' "$col" "$BX_TL" "$(repeat_ch "$BX_H" "$((w-2))")" "$BX_TR" "$C_RST"; }
box_mid() { local w="$1" col="${2:-$C_RED}"; printf '  %s%s%s%s%s\n' "$col" "$BX_ML" "$(repeat_ch "$BX_H" "$((w-2))")" "$BX_MR" "$C_RST"; }
box_bot() { local w="$1" col="${2:-$C_RED}"; printf '  %s%s%s%s%s\n' "$col" "$BX_BL" "$(repeat_ch "$BX_H" "$((w-2))")" "$BX_BR" "$C_RST"; }
box_line() {
  local w="$1" text="$2" col="${3:-$C_RED}"
  local inner=$(( w - 4 )) plain vlen pad
  plain="$(strip_ansi "$text")"
  vlen="${#plain}"
  if (( vlen > inner )); then
    text="$(trunc_plain "$plain" "$inner")"
    vlen="$(vis_len "$text")"
  fi
  pad=$(( inner - vlen ))
  (( pad < 0 )) && pad=0
  printf '  %s%s%s %s%s%s %s%s%s\n' "$col" "$BX_V" "$C_RST" "$text" "$C_RST" "$(repeat_ch " " "$pad")" "$col" "$BX_V" "$C_RST"
}

dir_size_human() {
  local p="$1"
  [[ -e "$p" ]] || { echo "0B"; return 0; }
  du -sh "$p" 2>/dev/null | awk '{print $1}' || echo "?"
}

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

# Pure-Bash TUI checklist for granular retention
read_key() {
  local k="" k2="" k3=""
  IFS= read -rsn1 k 2>/dev/null || { echo "EOF"; return 0; }
  [[ -z "$k" ]] && { echo "ENTER"; return 0; }
  if [[ "$k" == $'\x1b' ]]; then
    IFS= read -rsn1 -t 0.05 k2 2>/dev/null || { echo "ESC"; return 0; }
    if [[ "$k2" == "[" ]]; then
      IFS= read -rsn1 -t 0.05 k3 2>/dev/null || { echo "ESC"; return 0; }
      case "$k3" in
        A) echo "UP";; B) echo "DOWN";;
        5) IFS= read -rsn1 -t 0.05 _ 2>/dev/null || true; echo "PGUP";;
        6) IFS= read -rsn1 -t 0.05 _ 2>/dev/null || true; echo "PGDN";;
        *) echo "OTHER";;
      esac
    else echo "ESC"; fi
    return 0
  fi
  case "$k" in
    " ") echo "SPACE";; k) echo "UP";; j) echo "DOWN";;
    a|A) echo "ALL";; n|N) echo "NONE";; q|Q) echo "QUIT";; *) echo "OTHER";;
  esac
}

tui_enter() {
  [[ $IN_ALT_SCREEN -eq 1 ]] && return 0
  SAVED_STTY="$(stty -g 2>/dev/null || true)"
  printf '\033[?1049h\033[?25l\033[2J\033[H'
  IN_ALT_SCREEN=1; CURSOR_HIDDEN=1
}

tui_flush_frame() {
  local raw="$1" max_lines out="" ln count=0
  max_lines="$(term_lines)"
  while IFS= read -r ln; do
    count=$(( count + 1 ))
    (( count >= max_lines )) && break
    out+="${ln}"$'\033[K\n'
  done <<< "$raw"
  printf '\033[?2026h\033[H%s\033[J\033[?2026l' "$out"
}

tui_checklist() {
  local title="$1" subtitle="$2" count="$3"
  local sel=0 scroll=0 key i cols lines w inner view_h frame
  tui_enter
  while true; do
    cols="$(term_cols)"
    lines="$(term_lines)"
    w=$(( cols - 4 ))
    (( w > 96 )) && w=96
    (( w < 64 )) && w=64
    inner=$(( w - 4 ))
    view_h=$(( lines - 11 ))
    (( view_h < 4 )) && view_h=4
    (( sel < scroll )) && scroll=$sel
    (( sel >= scroll + view_h )) && scroll=$(( sel - view_h + 1 ))

    frame=$'\n'
    frame+="$(box_top "$w")"$'\n'
    frame+="$(box_line "$w" "${C_GOLD}${C_BOLD}${title}${C_RST}")"$'\n'
    frame+="$(box_line "$w" "${C_DIM}${subtitle}${C_RST}")"$'\n'
    frame+="$(box_mid "$w")"$'\n'
    for ((i = scroll; i < scroll + view_h && i < count; i++)); do
      local mark="${C_DIM}${ICO_CHK_OFF}${C_RST}"
      [[ "${CHK_STATE[$i]}" -eq 1 ]] && mark="${C_RED}${ICO_CHK_ON}${C_RST}"
      if [[ $i -eq $sel ]]; then
        local lt="${C_GOLD}${ICO_SEL}${C_RST} ${mark} ${C_BOLD}${CHK_LABELS[$i]}${C_RST}"
        local extra=$(( inner - $(vis_len "$lt") ))
        (( extra < 0 )) && extra=0
        frame+="  ${C_RED}${BX_V}${C_RST}${C_BG_SEL} ${lt}${C_BG_SEL}$(repeat_ch " " "$extra") ${C_RST}${C_RED}${BX_V}${C_RST}"$'\n'
      else
        frame+="$(box_line "$w" "  ${mark} ${CHK_LABELS[$i]}")"$'\n'
      fi
    done
    if (( count > view_h )); then
      frame+="$(box_line "$w" "${C_DIM}Showing $((scroll+1))-$(( scroll+view_h > count ? count : scroll+view_h )) of ${count}${C_RST}")"$'\n'
    fi
    frame+="$(box_bot "$w")"$'\n'
    frame+=$'\n'"  ${C_CYAN}${ICO_INFO}${C_RST} ${C_DIM}$(trunc_plain "${CHK_DESCS[$sel]}" "$((w-4))")${C_RST}"$'\n'
    frame+="  ${C_DIM}↑/↓ j/k Move   Space Toggle   a All   n None   Enter Confirm   q Quit${C_RST}"$'\n'
    tui_flush_frame "$frame"

    key="$(read_key)"
    case "$key" in
      UP)    (( sel > 0 )) && sel=$(( sel - 1 )) || sel=$(( count - 1 )) ;;
      DOWN)  (( sel < count - 1 )) && sel=$(( sel + 1 )) || sel=0 ;;
      PGUP)  sel=$(( sel - view_h )); (( sel < 0 )) && sel=0 ;;
      PGDN)  sel=$(( sel + view_h )); (( sel >= count )) && sel=$(( count - 1 )) ;;
      SPACE) CHK_STATE[$sel]=$(( 1 - CHK_STATE[$sel] )) ;;
      ALL)   for ((i=0; i<count; i++)); do CHK_STATE[$i]=1; done ;;
      NONE)  for ((i=0; i<count; i++)); do CHK_STATE[$i]=0; done ;;
      ENTER) return 0 ;;
      QUIT|ESC|EOF) cleanup_terminal; return 1 ;;
    esac
  done
}

# Interactive scrollable backup picker with file-list preview
SELECTED_BACKUP_PATH=""
tui_backup_picker() {
  SELECTED_BACKUP_PATH=""
  [[ -d "$BACKUP_ROOT" ]] || return 1
  local dirs=() d
  while read -r d; do [[ -n "$d" ]] && dirs+=("$d"); done < <(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -r)
  [[ ${#dirs[@]} -gt 0 ]] || return 1
  local labels=("Skip restoration (keep backups safe)")
  local paths=("")
  local sizes=("--")
  local files_prev=("No files will be overwritten; backups stay in $BACKUP_ROOT.")
  local i bn sz tag flist
  for ((i=0; i<${#dirs[@]}; i++)); do
    bn="$(basename "${dirs[$i]}")"
    sz="$(dir_size_human "${dirs[$i]}")"
    tag=""
    [[ -n "$MANIFEST_BACKUP" && "${dirs[$i]}" == "$MANIFEST_BACKUP" ]] && tag=" [ORIG]"
    labels+=("${bn}  (${sz})${tag}")
    paths+=("${dirs[$i]}")
    sizes+=("$sz")
    flist="$(cd "${dirs[$i]}" && find . \( -type f -o -type l \) 2>/dev/null | sed 's|^\./||' | sort | head -n 6 | paste -sd', ' - || true)"
    files_prev+=("${flist:-empty backup}")
  done
  local count="${#labels[@]}" sel=1 scroll=0 cols lines w inner view_h frame key
  [[ -n "$MANIFEST_BACKUP" ]] && for ((i=1; i<count; i++)); do [[ "${paths[$i]}" == "$MANIFEST_BACKUP" ]] && sel=$i; done
  tui_enter
  while true; do
    cols="$(term_cols)"
    lines="$(term_lines)"
    w=$(( cols - 4 ))
    (( w > 96 )) && w=96
    (( w < 64 )) && w=64
    inner=$(( w - 4 ))
    view_h=$(( lines - 13 ))
    (( view_h < 4 )) && view_h=4
    (( sel < scroll )) && scroll=$sel
    (( sel >= scroll + view_h )) && scroll=$(( sel - view_h + 1 ))

    frame=$'\n'
    frame+="$(box_top "$w" "$C_CYAN")"$'\n'
    frame+="$(box_line "$w" "${C_GOLD}${C_BOLD}Restore Backup? (${#dirs[@]} available)${C_RST}" "$C_CYAN")"$'\n'
    frame+="$(box_line "$w" "${C_DIM}Select a timestamped backup to restore, or skip.${C_RST}" "$C_CYAN")"$'\n'
    frame+="$(box_mid "$w" "$C_CYAN")"$'\n'
    for ((i = scroll; i < scroll + view_h && i < count; i++)); do
      if [[ $i -eq $sel ]]; then
        local lt="${C_GOLD}${ICO_SEL}${C_RST} ${C_BOLD}${labels[$i]}${C_RST}"
        local extra=$(( inner - $(vis_len "$lt") ))
        (( extra < 0 )) && extra=0
        frame+="  ${C_CYAN}${BX_V}${C_RST}${C_BG_SEL} ${lt}${C_BG_SEL}$(repeat_ch " " "$extra") ${C_RST}${C_CYAN}${BX_V}${C_RST}"$'\n'
      else
        frame+="$(box_line "$w" "  ${labels[$i]}" "$C_CYAN")"$'\n'
      fi
    done
    frame+="$(box_mid "$w" "$C_CYAN")"$'\n'
    frame+="$(box_line "$w" "${C_BOLD}Preview:${C_RST} ${C_DIM}${files_prev[$sel]}${C_RST}" "$C_CYAN")"$'\n'
    frame+="$(box_bot "$w" "$C_CYAN")"$'\n'
    frame+=$'\n'"  ${C_DIM}↑/↓ j/k Move   Enter Choose   q Skip${C_RST}"$'\n'
    tui_flush_frame "$frame"

    key="$(read_key)"
    case "$key" in
      UP)    (( sel > 0 )) && sel=$(( sel - 1 )) || sel=$(( count - 1 )) ;;
      DOWN)  (( sel < count - 1 )) && sel=$(( sel + 1 )) || sel=0 ;;
      ENTER) SELECTED_BACKUP_PATH="${paths[$sel]}"; return 0 ;;
      QUIT|ESC|EOF) SELECTED_BACKUP_PATH=""; return 0 ;;
    esac
  done
}

# Read manifest metadata
MANIFEST_MODE=""
MANIFEST_BACKUP=""
MANIFEST_INSTALLED_AT=""
MANIFEST_REPO=""
if [[ -f "$MANIFEST" ]]; then
  MANIFEST_MODE="$(grep '^mode=' "$MANIFEST" | cut -d= -f2- || true)"
  MANIFEST_BACKUP="$(grep '^backup_dir=' "$MANIFEST" | cut -d= -f2- || true)"
  MANIFEST_INSTALLED_AT="$(grep '^installed_at=' "$MANIFEST" | cut -d= -f2- || true)"
  MANIFEST_REPO="$(grep '^repo_dir=' "$MANIFEST" | cut -d= -f2- || true)"
fi

# ---------- Backup Table ----------
list_backups_table() {
  echo ""
  echo "  ${C_GOLD}${C_BOLD}Available dotz backups in ${BACKUP_ROOT}:${C_RST}"
  if [[ ! -d "$BACKUP_ROOT" ]]; then
    echo "  ${C_DIM}(none)${C_RST}"
    echo ""
    return 0
  fi
  local dirs=() d
  while read -r d; do [[ -n "$d" ]] && dirs+=("$d"); done < <(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -r)
  if [[ ${#dirs[@]} -eq 0 ]]; then
    echo "  ${C_DIM}(none)${C_RST}"
    echo ""
    return 0
  fi
  printf '  %s%-22s %-8s %-8s %s%s\n' "$C_BOLD" "TIMESTAMP" "SIZE" "TAG" "FILES" "$C_RST"
  printf '  %s\n' "$(repeat_ch "$BX_H" 70)"
  for d in "${dirs[@]}"; do
    local bn sz tag="" files
    bn="$(basename "$d")"
    sz="$(dir_size_human "$d")"
    [[ -n "$MANIFEST_BACKUP" && "$d" == "$MANIFEST_BACKUP" ]] && tag="ORIG"
    files="$(cd "$d" && find . \( -type f -o -type l \) 2>/dev/null | sed 's|^\./||' | paste -sd', ' - | cut -c1-44 || true)"
    printf '  %-22s %-8s %s%-8s%s %s\n' "$bn" "$sz" "$C_CYAN" "${tag:--}" "$C_RST" "$files"
  done
  echo ""
}

# ---------- Quick Maintenance Shortcuts ----------
if [[ $LIST_BACKUPS -eq 1 ]]; then
  list_backups_table
  exit 0
fi

acquire_lock

if [[ $RESET_BOOT_GUARD -eq 1 ]]; then
  if [[ -f "$BOOT_GUARD" ]]; then
    run_cmd rm -f "$BOOT_GUARD"
    ok "Cleared $BOOT_GUARD (Safe Mode crash counter reset)."
  else
    info "No boot-guard.json present."
  fi
  exit 0
fi

if [[ $ONLY_CACHE -eq 1 ]]; then
  if [[ -d "$DOTZ_CACHE_DIR" ]]; then
    sz="$(dir_size_human "$DOTZ_CACHE_DIR")"
    run_cmd rm -rf "$DOTZ_CACHE_DIR"
    ok "Cleared dotz cache ($DOTZ_CACHE_DIR, freed $sz)."
  else
    info "No cache directory at $DOTZ_CACHE_DIR."
  fi
  exit 0
fi

# Standalone --remove-venv (when not also uninstalling via --purge-data)
if [[ $REMOVE_VENV -eq 1 && $PURGE_DATA -eq 0 && $ASSUME_YES -eq 1 ]]; then
  if [[ -d "$DEPTH_VENV" ]]; then
    sz="$(dir_size_human "$DEPTH_VENV")"
    run_cmd rm -rf "$DEPTH_VENV"
    ok "Removed AI cutout venv ($DEPTH_VENV, freed $sz)."
  else
    info "No AI cutout venv at $DEPTH_VENV."
  fi
  exit 0
fi

# ---------- Pre-Flight Summary ----------
RUNNING_PIDS=()
while read -r p; do [[ -n "$p" ]] && RUNNING_PIDS+=("$p"); done < <(dotz_running_pids | sort -u)

print_preflight() {
  local cols w=74
  cols="$(term_cols)"
  (( cols - 4 < w )) && w=$(( cols - 4 ))
  echo ""
  box_top "$w"
  box_line "$w" "${C_GOLD}dotz Uninstaller & Backup Restorer${C_RST}"
  box_mid "$w"
  [[ $DRY_RUN -eq 1 ]] && box_line "$w" "${C_GOLD}[DRY-RUN]${C_RST} Zero files or processes will be modified."
  local shell_state="not present"
  if [[ -L "$TARGET_SHELL" ]]; then shell_state="symlink -> $(readlink "$TARGET_SHELL")"
  elif [[ -d "$TARGET_SHELL" ]]; then shell_state="standalone copy ($(dir_size_human "$TARGET_SHELL"))"
  fi
  box_line "$w" "${C_BOLD}Shell:${C_RST}     $shell_state"
  [[ -n "$MANIFEST_INSTALLED_AT" ]] && box_line "$w" "${C_BOLD}Manifest:${C_RST}  mode=${MANIFEST_MODE:-?} • installed=${MANIFEST_INSTALLED_AT}"
  box_line "$w" "${C_BOLD}Service:${C_RST}   $( [[ -f "$SERVICE_FILE" ]] && echo "dotz.service present" || echo "none" ) • running PIDs: ${#RUNNING_PIDS[@]}"
  box_line "$w" "${C_BOLD}Theme bak:${C_RST} $( [[ -d "$THEME_SNAPSHOT" ]] && echo "snapshot found (rollback available)" || echo "none" )"
  box_line "$w" "${C_BOLD}Disk use:${C_RST}  config=$(dir_size_human "$DOTZ_CFG_DIR") • data=$(dir_size_human "$DOTZ_DATA_DIR") • cache=$(dir_size_human "$DOTZ_CACHE_DIR")"
  if [[ -d "$DOTZ_DATA_DIR/clipboard-images" || -d "$DEPTH_VENV" ]]; then
    box_line "$w" "           clip-images=$(dir_size_human "$DOTZ_DATA_DIR/clipboard-images") • depth-venv=$(dir_size_human "$DEPTH_VENV")"
  fi
  box_bot "$w"
  echo ""
}

print_preflight
[[ -d "$BACKUP_ROOT" ]] && list_backups_table

# Granular retention flags
DEL_CACHE=$PURGE_CACHE
DEL_VENV=$REMOVE_VENV
DEL_BINS=$REMOVE_BINARIES
DEL_CLIP=0
DEL_CFG=0
DEL_PERSONAL=0
DEL_STATE=0

if [[ $PURGE_DATA -eq 1 ]]; then
  DEL_CACHE=1; DEL_VENV=1; DEL_CLIP=1; DEL_CFG=1; DEL_PERSONAL=1; DEL_STATE=1
elif [[ $USE_TUI -eq 1 ]]; then
  CHK_LABELS=(
    "Caches ($(dir_size_human "$DOTZ_CACHE_DIR")) — thumbnails, link previews, depth masks"
    "AI Depth Venv ($(dir_size_human "$DEPTH_VENV")) — rembg Python env"
    "Compiled C11 binaries inside repo/scripts/"
    "Clipboard history & images ($(dir_size_human "$DOTZ_DATA_DIR/clipboard-images"))"
    "User config, custom themes & plugins ($(dir_size_human "$DOTZ_CFG_DIR"))"
    "Personal data (notes, alarms, pomodoro, snippets, notifications)"
    "Runtime state (boot-guard, logs, theme snapshot)"
  )
  CHK_DESCS=(
    "Safe to delete — rebuilt automatically if reinstalled."
    "Optional neural cutout backend (~1.2 GB if installed)."
    "Gitignored binaries built by build-native.sh."
    "Deletes clipboard.json, clipboard-blobs/, and clipboard-images/."
    "Deletes config.json, theme-engine.json, low-vram, user colors/plugins."
    "Deletes notes.json, alarms.json, pomodoro.json, snippets.json, etc."
    "Deletes ~/.local/state/dotz/ (do this after theme rollback!)."
  )
  CHK_STATE=($DEL_CACHE $DEL_VENV $DEL_BINS $DEL_CLIP $DEL_CFG $DEL_PERSONAL $DEL_STATE)
  if ! tui_checklist "dotz Uninstall — Choose What to Remove" "Notes, clipboard & backups stay safe unless you check them" 7; then
    echo "  Cancelled."
    exit 0
  fi
  DEL_CACHE="${CHK_STATE[0]}"
  DEL_VENV="${CHK_STATE[1]}"
  DEL_BINS="${CHK_STATE[2]}"
  DEL_CLIP="${CHK_STATE[3]}"
  DEL_CFG="${CHK_STATE[4]}"
  DEL_PERSONAL="${CHK_STATE[5]}"
  DEL_STATE="${CHK_STATE[6]}"
  if [[ $NO_RESTORE -eq 0 && -z "$RESTORE_DIR" && -d "$BACKUP_ROOT" ]]; then
    tui_backup_picker || true
    if [[ -n "$SELECTED_BACKUP_PATH" ]]; then
      RESTORE_DIR="$SELECTED_BACKUP_PATH"
    else
      NO_RESTORE=1
    fi
  fi
  cleanup_terminal
else
  if [[ $ASSUME_YES -eq 0 && $DRY_RUN -eq 0 ]]; then
    confirm_prompt "Proceed with removing dotz shell and integrations?" "y" || { info "Cancelled."; exit 0; }
  fi
fi

# Offer theme rollback before removing binaries
if [[ -d "$THEME_SNAPSHOT" && $ROLLBACK_THEME -eq 0 && $ASSUME_YES -eq 0 && $DRY_RUN -eq 0 ]]; then
  if confirm_prompt "Roll back OS-wide Theme Engine changes (dotz-theme rollback) first?" "y"; then
    ROLLBACK_THEME=1
  fi
fi

# ---------- Step 1: Optional State Export Before Purge ----------
if [[ -n "$EXPORT_FILE" ]]; then
  db="$SRC_SHELL/scripts/dotz-discover/dotz-discover"
  if [[ -x "$db" ]]; then
    if [[ $DRY_RUN -eq 1 ]]; then
      info "[dry-run] $db export-state $EXPORT_FILE"
    else
      "$db" export-state "$EXPORT_FILE"
      chmod 0600 "$EXPORT_FILE" 2>/dev/null || true
      ok "Exported personal state to $EXPORT_FILE (0600)"
    fi
  else
    warn "dotz-discover not found — skipping --export-before-purge."
  fi
fi

# ---------- Step 2: Optional Theme Rollback (BEFORE removing binaries!) ----------
if [[ $ROLLBACK_THEME -eq 1 ]]; then
  tbin=""
  for cand in "$TARGET_SHELL/scripts/theme-engine/dotz-theme" "$SRC_SHELL/scripts/theme-engine/dotz-theme"; do
    [[ -x "$cand" ]] && { tbin="$cand"; break; }
  done
  if [[ -n "$tbin" ]]; then
    if [[ $DRY_RUN -eq 1 ]]; then
      info "[dry-run] $tbin rollback"
    else
      "$tbin" rollback >/dev/null 2>&1 && ok "Rolled back OS-wide Theme Engine snapshot" || warn "dotz-theme rollback reported no snapshot or error"
    fi
  else
    warn "dotz-theme binary not found — cannot run rollback."
  fi
fi

# ---------- Step 3: Scoped Clean Shutdown ----------
if [[ $KEEP_SYSTEMD -eq 0 && -f "$SERVICE_FILE" ]]; then
  if [[ $DRY_RUN -eq 1 ]]; then
    info "[dry-run] systemctl --user disable --now dotz.service && rm $SERVICE_FILE && daemon-reload"
  else
    command -v systemctl >/dev/null 2>&1 && systemctl --user disable --now dotz.service 2>/dev/null || true
    rm -f "$SERVICE_FILE"
    command -v systemctl >/dev/null 2>&1 && systemctl --user daemon-reload 2>/dev/null || true
    ok "Stopped, disabled, and removed dotz.service"
  fi
fi

if [[ ${#RUNNING_PIDS[@]} -gt 0 ]]; then
  if [[ $DRY_RUN -eq 1 ]]; then
    info "[dry-run] stop dotz-owned PIDs: ${RUNNING_PIDS[*]}"
  else
    for p in "${RUNNING_PIDS[@]}"; do kill "$p" 2>/dev/null || true; done
    sleep 0.2
    for p in "${RUNNING_PIDS[@]}"; do kill -0 "$p" 2>/dev/null && kill -9 "$p" 2>/dev/null || true; done
    ok "Stopped dotz-owned Quickshell PID(s): ${RUNNING_PIDS[*]}"
  fi
fi

# Clean strictly dotz-owned orphans
if [[ $DRY_RUN -eq 0 ]]; then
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
fi

# ---------- Step 4: Surgical Hyprland Cleanup ----------
strip_fenced_block() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  grep -q ">>> dotz >>>" "$file" || return 0
  if [[ $DRY_RUN -eq 1 ]]; then
    info "[dry-run] strip fenced dotz block from $file (atomic)"
    return 0
  fi
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$file" <<'PY'
import os, re, sys, tempfile
p = sys.argv[1]
txt = open(p, encoding="utf-8").read()
cleaned = re.sub(r"\n*(?:--|#)\s*>>> dotz >>>[\s\S]*?(?:--|#)\s*<<< dotz <<<\n*", "\n", txt)
cleaned = cleaned.strip("\n") + "\n" if cleaned.strip() else ""
d = os.path.dirname(p) or "."
fd, tmp = tempfile.mkstemp(prefix=".hypr-", suffix=".tmp", dir=d)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(cleaned)
    os.replace(tmp, p)
except Exception:
    try: os.unlink(tmp)
    except OSError: pass
    raise
PY
  else
    awk '/>>> dotz >>>/{skip=1;next} /<<< dotz <<</{skip=0;next} !skip{print}' "$file" > "${file}.dotz-tmp" && mv "${file}.dotz-tmp" "$file"
  fi
  ok "Stripped fenced dotz block from $file"
}

if [[ $KEEP_HYPR -eq 0 ]]; then
  strip_fenced_block "$HYPR_DIR/hyprland.lua"
  strip_fenced_block "$HYPR_DIR/hyprland.conf"
  for drop in "$HYPR_DIR/dotz.lua" "$HYPR_DIR/dotz.conf"; do
    if [[ -e "$drop" || -L "$drop" ]]; then
      run_cmd rm -f "$drop"
      ok "Removed $drop"
    fi
  done
else
  info "Kept Hyprland integration (--keep-hypr)."
fi

# ---------- Step 5: Remove Installed Shell ----------
if [[ -e "$TARGET_SHELL" || -L "$TARGET_SHELL" ]]; then
  run_cmd rm -rf "$TARGET_SHELL"
  ok "Removed $TARGET_SHELL"
else
  info "$TARGET_SHELL was not present"
fi

# ---------- Step 6: Optional Backup Restoration ----------
if [[ $NO_RESTORE -eq 0 ]]; then
  PICK_BACKUP="$RESTORE_DIR"
  if [[ -z "$PICK_BACKUP" && -n "$MANIFEST_BACKUP" && -d "$MANIFEST_BACKUP" ]]; then
    PICK_BACKUP="$MANIFEST_BACKUP"
  fi
  if [[ -z "$PICK_BACKUP" && -d "$BACKUP_ROOT" ]]; then
    PICK_BACKUP="$(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -r | head -n1 || true)"
  fi
  if [[ -n "$PICK_BACKUP" && -d "$PICK_BACKUP" ]]; then
    if [[ -n "$RESTORE_DIR" && $USE_TUI -eq 1 ]] || confirm_prompt "Restore previous files from $PICK_BACKUP?" "y"; then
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

# ---------- Step 7: Granular Data / Cache / Venv / Binaries Cleanup ----------
remove_target() {
  local target="$1"
  [[ -e "$target" || -L "$target" ]] || return 0
  if [[ $DRY_RUN -eq 1 ]]; then
    info "${C_DIM}[dry-run] would remove $target${C_RST}"
  else
    rm -rf "$target"
    ok "Removed $target"
  fi
}

[[ $DEL_CACHE -eq 1 ]] && remove_target "$DOTZ_CACHE_DIR"
[[ $DEL_VENV -eq 1 ]] && remove_target "$DEPTH_VENV"
[[ $DEL_CFG -eq 1 ]] && remove_target "$DOTZ_CFG_DIR"
[[ $DEL_STATE -eq 1 ]] && remove_target "$DOTZ_STATE_DIR"

if [[ $DEL_CLIP -eq 1 ]]; then
  for p in "$DOTZ_DATA_DIR/clipboard.json" "$DOTZ_DATA_DIR/clipboard-blobs" "$DOTZ_DATA_DIR/clipboard-images"; do
    remove_target "$p"
  done
fi

if [[ $DEL_PERSONAL -eq 1 ]]; then
  for p in notes.json alarms.json pomodoro.json snippets.json frecency.json spotlight-history.json depth.json taskmgr.json notifications.json clock.json; do
    remove_target "$DOTZ_DATA_DIR/$p"
  done
fi

if [[ $PURGE_DATA -eq 1 ]]; then
  remove_target "$DOTZ_DATA_DIR"
else
  [[ -f "$MANIFEST" ]] && remove_target "$MANIFEST"
  [[ $DEL_PERSONAL -eq 0 ]] && info "Preserved personal data in $DOTZ_DATA_DIR (use --purge-data to wipe all)."
fi

if [[ $DEL_BINS -eq 1 ]]; then
  for b in taskmgr-probe/taskmgr-probe theme-engine/dotz-theme dotz-vault/dotz-vault \
           extract-palette/dotz-palette depth-mask/dotz-mask dotz-clip/dotz-clip \
           dotz-discover/dotz-discover dotz-link/dotz-link; do
    remove_target "$SRC_SHELL/scripts/$b"
  done
fi

# Hyprland configerrors check if running (socket-safe)
if [[ $DRY_RUN -eq 0 && $KEEP_HYPR -eq 0 ]] && command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  if hyprctl version >/dev/null 2>&1; then
    cerrs="$(hyprctl configerrors 2>/dev/null || true)"
    [[ -z "$cerrs" ]] && ok "hyprctl configerrors: clean" || warn "hyprctl configerrors: $cerrs"
  fi
fi

echo ""
echo "  ${C_GREEN}${ICO_OK}${C_RST} ${C_BOLD}dotz uninstalled cleanly.${C_RST} Run ${C_CYAN}hyprctl reload${C_RST} to refresh Hyprland."
echo ""
