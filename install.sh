#!/usr/bin/env bash
# ==============================================================================
#  dotz — Sonic Mania Desktop Shell Portable Installer
#  Safe • Idempotent • Timestamped Backups • Easy Uninstall
# ==============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_SHELL="$REPO_DIR/config/quickshell/dotz"

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
TARGET_SHELL="$XDG_CONFIG_HOME/quickshell/dotz"
DOTZ_CFG_DIR="$XDG_CONFIG_HOME/dotz"
DOTZ_DATA_DIR="$XDG_DATA_HOME/dotz"
BACKUP_ROOT="$XDG_DATA_HOME/dotz-backups"
HYPR_DIR="$XDG_CONFIG_HOME/hypr"

MODE="link"          # "link" (symlink, easy git pull) | "copy" (standalone)
DRY_RUN=0
ASSUME_YES=0
DO_HYPR=1
DO_DEPTH_AI=0
DO_LAUNCH=0
INIT_THEME=""

# ---------- ANSI palette (auto-disabled if NO_COLOR or non-TTY) ----------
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
${C_GOLD}dotz Installer${C_RST} — Portable Sonic Mania desktop shell for Hyprland (Quickshell)

Usage: ./install.sh [OPTIONS]

Options:
  --link            Symlink into ~/.config/quickshell/dotz (default, easy git pull)
  --copy            Copy files instead of symlinking (standalone install)
  --theme <id>      Set initial color theme (e.g. mania-enhanced, tokyo-night, mania)
  --no-hypr         Skip modifying Hyprland config (prints snippet instead)
  --depth-ai        Install optional rembg AI cutout venv (~/.local/share/dotz/depth-venv)
  --launch          Launch dotz automatically after installing
  --dry-run         Preview every action without modifying any file
  -y, --yes         Non-interactive mode (accept defaults automatically)
  -h, --help        Show this help message

Examples:
  ./install.sh
  ./install.sh --theme mania-enhanced --yes
  ./install.sh --copy --no-hypr --dry-run
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --link)      MODE="link" ;;
    --copy)      MODE="copy" ;;
    --no-hypr)   DO_HYPR=0 ;;
    --depth-ai)  DO_DEPTH_AI=1 ;;
    --launch)    DO_LAUNCH=1 ;;
    --dry-run)   DRY_RUN=1 ;;
    -y|--yes)    ASSUME_YES=1 ;;
    --theme)
      [[ $# -ge 2 ]] || { echo "Error: --theme requires a theme id" >&2; exit 1; }
      INIT_THEME="$2"; shift ;;
    -h|--help)   usage; exit 0 ;;
    *)           echo "Unknown option: $1 (try --help)" >&2; exit 1 ;;
  esac
  shift
done

# ---------- Helpers ----------
banner() {
  echo ""
  echo "${C_BLUE}  +==================================================================+${C_RST}"
  echo "${C_BLUE}  |${C_GOLD}       ██████╗   ██████╗  ████████╗ ███████╗                      ${C_BLUE}|${C_RST}"
  echo "${C_BLUE}  |${C_GOLD}       ██╔══██╗ ██╔═══██╗ ╚══██╔══╝ ╚══███╔╝   ${C_CYAN}SONIC MANIA SHELL${C_BLUE}  |${C_RST}"
  echo "${C_BLUE}  |${C_GOLD}       ██║  ██║ ██║   ██║    ██║      ███╔╝    ${C_DIM}Quickshell • Qt 6${C_BLUE}  |${C_RST}"
  echo "${C_BLUE}  |${C_GOLD}       ██████╔╝ ╚██████╔╝    ██║     ███████╗  ${C_GREEN}22 Color Themes  ${C_BLUE}  |${C_RST}"
  echo "${C_BLUE}  |${C_GOLD}       ╚═════╝   ╚═════╝     ╚═╝     ╚══════╝                     ${C_BLUE}|${C_RST}"
  echo "${C_BLUE}  +==================================================================+${C_RST}"
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "  ${C_GOLD}[DRY-RUN MODE]${C_RST} No files will be modified."
  fi
  echo ""
}

act() {
  local num="$1" total="$2" title="$3"
  local filled=$(( num * 20 / total ))
  local empty=$(( 20 - filled ))
  local bar="" i
  for ((i = 0; i < filled; i++)); do bar+="█"; done
  for ((i = 0; i < empty; i++)); do bar+="░"; done
  echo ""
  echo "${C_CYAN}[${bar}]${C_RST} ${C_GOLD}ACT ${num}/${total}${C_RST} ${C_BOLD}${title}${C_RST}"
}

ok()   { echo "  ${C_GREEN}✔${C_RST} $*"; }
warn() { echo "  ${C_GOLD}!${C_RST} $*"; }
info() { echo "  ${C_BLUE}•${C_RST} $*"; }
fail() { echo "  ${C_RED}✖${C_RST} $*" >&2; }

run() {
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "  ${C_DIM}[dry-run] $*${C_RST}"
  else
    "$@"
  fi
}

confirm() {
  local prompt="$1" default="${2:-y}"
  if [[ $ASSUME_YES -eq 1 ]]; then return 0; fi
  local hint="[Y/n]"; [[ "$default" == "n" ]] && hint="[y/N]"
  local ans=""
  read -r -p "  ${C_GOLD}?${C_RST} ${prompt} ${C_DIM}${hint}${C_RST} " ans || ans=""
  ans="${ans:-$default}"
  [[ "$ans" =~ ^[Yy] ]]
}

detect_distro() {
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    echo "${ID:-unknown}"
  else
    echo "unknown"
  fi
}

# ---------- Sanity check ----------
[[ -d "$SRC_SHELL" && -f "$SRC_SHELL/shell.qml" ]] || {
  fail "Could not find dotz shell at $SRC_SHELL"
  exit 1
}

if [[ -n "$INIT_THEME" && ! -f "$SRC_SHELL/theme/themes/${INIT_THEME}.json" ]]; then
  fail "Unknown theme '$INIT_THEME'. Available themes:"
  ls "$SRC_SHELL/theme/themes"/*.json | xargs -n1 basename | sed 's/\.json$//' | sort | sed 's/^/    - /'
  exit 1
fi

banner

# ---------- ACT 1: Dependency Doctor ----------
act 1 6 "Checking System Dependencies"

MISSING_REQ=()
MISSING_OPT=()

check_cmd() {
  local cmd="$1" label="$2" req="$3"
  if command -v "$cmd" >/dev/null 2>&1; then
    ok "$label"
  elif [[ "$req" == "req" ]]; then
    fail "$label (missing)"
    MISSING_REQ+=("$cmd")
  else
    warn "$label (optional, missing)"
    MISSING_OPT+=("$cmd")
  fi
}

check_cmd "hyprland"      "Hyprland compositor" req
check_cmd "qs"            "Quickshell (qs)" req
check_cmd "python3"       "Python 3" req
check_cmd "wl-copy"       "wl-clipboard (wl-copy / wl-paste)" req
check_cmd "pw-play"       "PipeWire audio (pw-play)" req
check_cmd "cava"          "CAVA audio visualizer" opt
check_cmd "brightnessctl" "brightnessctl (backlight OSD)" opt
check_cmd "nm-applet"     "network-manager-applet (Wi-Fi tray)" opt

if command -v python3 >/dev/null 2>&1; then
  if python3 -c "import PIL, numpy" >/dev/null 2>&1; then
    ok "Python Pillow + NumPy (depth cutouts & link previews)"
  else
    warn "Python Pillow / NumPy missing (recommended for cutouts, palette & link icons)"
    MISSING_OPT+=("python-pillow/numpy")
  fi
fi

if command -v fc-list >/dev/null 2>&1 && fc-list | grep -qi "JetBrainsMono Nerd Font"; then
  ok "JetBrainsMono Nerd Font"
else
  warn "JetBrainsMono Nerd Font (recommended for clean UI text)"
  MISSING_OPT+=("jetbrains-mono-nerd")
fi

if [[ ${#MISSING_REQ[@]} -gt 0 || ${#MISSING_OPT[@]} -gt 0 ]]; then
  DISTRO="$(detect_distro)"
  echo ""
  case "$DISTRO" in
    arch|endeavouros|cachyos|manjaro)
      info "Arch hint: ${C_CYAN}sudo pacman -S --needed hyprland quickshell python python-pillow python-numpy wl-clipboard pipewire cava brightnessctl network-manager-applet ttf-jetbrains-mono-nerd${C_RST}" ;;
    fedora)
      info "Fedora hint: ${C_CYAN}sudo dnf install hyprland python3-pillow python3-numpy wl-clipboard pipewire-utils cava brightnessctl network-manager-applet${C_RST}" ;;
    ubuntu|debian|pop)
      info "Debian/Ubuntu hint: ${C_CYAN}sudo apt install python3-pil python3-numpy wl-clipboard pipewire-bin cava brightnessctl network-manager-gnome${C_RST}" ;;
    *)
      info "Install missing tools via your distro's package manager (see README.md)." ;;
  esac
  if [[ ${#MISSING_REQ[@]} -gt 0 && $DRY_RUN -eq 0 && $ASSUME_YES -eq 0 ]]; then
    confirm "Some required packages are missing. Continue installing dotz files anyway?" "y" || exit 1
  fi
fi

# ---------- Interactive install choices (when TTY & not -y) ----------
if [[ $ASSUME_YES -eq 0 && $DRY_RUN -eq 0 && -t 0 ]]; then
  echo ""
  echo "  ${C_BOLD}Install mode:${C_RST} [1] Symlink (easy git pull updates)  [2] Standalone copy"
  read -r -p "  ${C_GOLD}?${C_RST} Choose mode ${C_DIM}[1]${C_RST} " m_ans || m_ans=""
  [[ "$m_ans" == "2" ]] && MODE="copy" || MODE="link"

  if [[ -z "$INIT_THEME" ]]; then
    echo ""
    echo "  ${C_BOLD}Starter theme:${C_RST} [1] Keep current/Mania Classic  [2] Mania Enhanced (zero eyestrain)  [3] Tokyo Night  [4] Catppuccin Mocha"
    read -r -p "  ${C_GOLD}?${C_RST} Choose theme ${C_DIM}[1]${C_RST} " t_ans || t_ans=""
    case "$t_ans" in
      2) INIT_THEME="mania-enhanced" ;;
      3) INIT_THEME="tokyo-night" ;;
      4) INIT_THEME="catppuccin-mocha" ;;
      *) INIT_THEME="" ;;
    esac
  fi
fi

# ---------- ACT 2: Safe Timestamped Backup ----------
act 2 6 "Creating Timestamped Backup"

STAMP="$(date +%Y-%m-%d_%H%M%S)"
BACKUP_DIR="$BACKUP_ROOT/$STAMP"
if [[ -e "$BACKUP_DIR" ]]; then
  n=2
  while [[ -e "${BACKUP_DIR}-${n}" ]]; do n=$((n + 1)); done
  BACKUP_DIR="${BACKUP_DIR}-${n}"
fi
BACKED_UP=0

# Detect if dotz is already installed so re-installs keep the user's original backup intact
PREV_MANIFEST="$DOTZ_DATA_DIR/install-manifest.txt"
ALREADY_OURS=0
if [[ -L "$TARGET_SHELL" && "$(readlink -f "$TARGET_SHELL" 2>/dev/null || true)" == "$(readlink -f "$SRC_SHELL")" ]]; then
  ALREADY_OURS=1
elif [[ -f "$PREV_MANIFEST" ]]; then
  ALREADY_OURS=1
fi

backup_path() {
  local p="$1"
  local rel="${p#$HOME/}"
  if [[ -e "$p" || -L "$p" ]]; then
    local dest="$BACKUP_DIR/$rel"
    run mkdir -p "$(dirname "$dest")"
    if [[ -L "$p" ]]; then
      if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] record symlink $p -> $(readlink "$p")"
      else
        cp -P "$p" "$dest"
      fi
    else
      run cp -a "$p" "$dest"
    fi
    BACKED_UP=1
    ok "Backed up ~/$rel"
  fi
}

if [[ $ALREADY_OURS -eq 0 ]]; then
  backup_path "$TARGET_SHELL"
  [[ -f "$HYPR_DIR/hyprland.lua" ]]  && ! grep -q ">>> dotz >>>" "$HYPR_DIR/hyprland.lua"  && backup_path "$HYPR_DIR/hyprland.lua"
  [[ -f "$HYPR_DIR/hyprland.conf" ]] && ! grep -q ">>> dotz >>>" "$HYPR_DIR/hyprland.conf" && backup_path "$HYPR_DIR/hyprland.conf"
else
  info "Existing dotz install detected — preserving your original pre-dotz backup."
fi
[[ -f "$DOTZ_CFG_DIR/config.json" && -n "$INIT_THEME" ]] && backup_path "$DOTZ_CFG_DIR/config.json"

if [[ $BACKED_UP -eq 0 ]]; then
  ok "Fresh install — nothing needed backing up"
else
  info "Backup folder: ${C_CYAN}$BACKUP_DIR${C_RST}"
fi

# ---------- ACT 3: Install dotz Shell ----------
act 3 6 "Installing dotz Shell (${MODE} mode)"

run mkdir -p "$XDG_CONFIG_HOME/quickshell" "$DOTZ_CFG_DIR" "$DOTZ_DATA_DIR"
run chmod +x "$SRC_SHELL/scripts/start-dotz.sh" "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh" 2>/dev/null || true

if [[ -L "$TARGET_SHELL" || -e "$TARGET_SHELL" ]]; then
  run rm -rf "$TARGET_SHELL"
fi

if [[ "$MODE" == "link" ]]; then
  run ln -s "$SRC_SHELL" "$TARGET_SHELL"
  ok "Linked $TARGET_SHELL -> $SRC_SHELL"
else
  run cp -a "$SRC_SHELL" "$TARGET_SHELL"
  # Remove Python bytecode cache from standalone copy
  if [[ $DRY_RUN -eq 0 ]]; then
    find "$TARGET_SHELL" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
    chmod +x "$TARGET_SHELL/scripts/start-dotz.sh" 2>/dev/null || true
  fi
  ok "Copied dotz shell to $TARGET_SHELL"
fi

# Optionally write initial theme into config.json (preserving all existing keys!)
if [[ -n "$INIT_THEME" ]]; then
  if [[ $DRY_RUN -eq 1 ]]; then
    info "[dry-run] set theme.active=\"$INIT_THEME\" in $DOTZ_CFG_DIR/config.json"
  else
    python3 - "$DOTZ_CFG_DIR/config.json" "$INIT_THEME" << 'PY'
import json, os, sys
cfg_path, theme = sys.argv[1], sys.argv[2]
data = {}
if os.path.isfile(cfg_path):
    try:
        data = json.load(open(cfg_path))
    except Exception:
        data = {}
if not isinstance(data, dict):
    data = {}
data.setdefault("theme", {})
if isinstance(data["theme"], dict):
    data["theme"]["active"] = theme
else:
    data["theme"] = {"active": theme}
os.makedirs(os.path.dirname(cfg_path), exist_ok=True)
with open(cfg_path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
PY
    ok "Set initial theme to ${C_GOLD}${INIT_THEME}${C_RST}"
  fi
fi

# Record manifest for ultra-clean uninstall (preserve original pre-dotz backup_dir on re-install!)
MANIFEST="$DOTZ_DATA_DIR/install-manifest.txt"
FINAL_BACKUP=""
if [[ $BACKED_UP -eq 1 && $ALREADY_OURS -eq 0 ]]; then
  FINAL_BACKUP="$BACKUP_DIR"
elif [[ -f "$MANIFEST" ]]; then
  FINAL_BACKUP="$(grep '^backup_dir=' "$MANIFEST" | cut -d= -f2- || true)"
elif [[ $BACKED_UP -eq 1 ]]; then
  FINAL_BACKUP="$BACKUP_DIR"
fi
if [[ $DRY_RUN -eq 0 ]]; then
  cat > "$MANIFEST" <<EOF
installed_at=$STAMP
repo_dir=$REPO_DIR
mode=$MODE
target_shell=$TARGET_SHELL
backup_dir=$FINAL_BACKUP
hypr_mode=none
EOF
fi

# ---------- ACT 4: Hyprland Integration (Lua & Conf) ----------
act 4 6 "Configuring Hyprland Integration"

HYPR_MODE="none"
write_lua_dropin() {
  local drop="$HYPR_DIR/dotz.lua"
  local main="$HYPR_DIR/hyprland.lua"
  run mkdir -p "$HYPR_DIR"
  if [[ $DRY_RUN -eq 1 ]]; then
    info "[dry-run] write $drop and add fenced dofile() block to $main"
    HYPR_MODE="lua"
    return
  fi
  cat > "$drop" << 'LUA'
-- Generated by dotz/install.sh — edit freely or run dotz/uninstall.sh to remove.
local dotz_dir = os.getenv("HOME") .. "/.config/quickshell/dotz"
local dotz_start = dotz_dir .. "/scripts/start-dotz.sh"
local dotz_ipc = "qs -p " .. dotz_dir .. " ipc call dotz "

-- Start dotz on login & restart cleanly on reload
hl.on("config.reloaded", function()
    hl.exec_cmd("if pgrep -x qs >/dev/null; then pkill -x qs && sleep 0.1; fi; " .. dotz_start .. " &")
end)

-- Disable double compositor animations on dotz layer surfaces
hl.layer_rule({
    name = "dotz-no-anim",
    match = { namespace = "^dotz-.*" },
    no_anim = true,
})

-- Float and center all detached dotz / Quickshell windows (Settings, Task Manager, etc.)
hl.window_rule({
    name = "dotz-float-class",
    match = { class = "^(org\\.quickshell|quickshell|qs)$" },
    float = true,
    center = true,
})
hl.window_rule({
    name = "dotz-float-title",
    match = { title = "^(dotz Settings|Task Manager)$" },
    float = true,
    center = true,
})

-- Keybinds (customize freely!)
hl.bind("Super_L",                   hl.dsp.exec_cmd(dotz_ipc .. "toggleLauncher"),    { release = true })
hl.bind("SUPER + V",                 hl.dsp.exec_cmd(dotz_ipc .. "toggleClipboard"))
hl.bind("SUPER + SHIFT + V",         hl.dsp.exec_cmd(dotz_ipc .. "toggleFavorites"))
hl.bind("SUPER + semicolon",         hl.dsp.exec_cmd(dotz_ipc .. "toggleEmoji"))
hl.bind("SUPER + SHIFT + semicolon", hl.dsp.exec_cmd(dotz_ipc .. "toggleEmoji"))
hl.bind("SUPER + ALT + K",           hl.dsp.exec_cmd(dotz_ipc .. "toggleKaomoji"))
hl.bind("SUPER + equal",             hl.dsp.exec_cmd(dotz_ipc .. "toggleCalc"))
hl.bind("SUPER + SHIFT + P",         hl.dsp.exec_cmd(dotz_ipc .. "toggleCommands"))
hl.bind("SUPER + SHIFT + E",         hl.dsp.exec_cmd(dotz_ipc .. "toggleEditMode"))
hl.bind("SUPER + L",                 hl.dsp.exec_cmd(dotz_ipc .. "lock"))
hl.bind("CTRL + SHIFT + Escape",     hl.dsp.exec_cmd(dotz_ipc .. "toggleTaskManager"))
hl.bind("XF86PowerOff",              hl.dsp.exec_cmd(dotz_ipc .. "togglePower"),       { locked = true })
LUA

  if [[ -f "$main" ]]; then
    if grep -q ">>> dotz >>>" "$main"; then
      ok "hyprland.lua already wired to dotz.lua"
    else
      cat >> "$main" << 'EOF'

-- >>> dotz >>>
pcall(dofile, os.getenv("HOME") .. "/.config/hypr/dotz.lua")
-- <<< dotz <<<
EOF
      ok "Added fenced dotz loader to $main"
    fi
  else
    cat > "$main" << 'EOF'
-- >>> dotz >>>
pcall(dofile, os.getenv("HOME") .. "/.config/hypr/dotz.lua")
-- <<< dotz <<<
EOF
    ok "Created $main with fenced dotz loader"
  fi
  ok "Wrote $drop (float rules + keybinds + auto-start)"
  HYPR_MODE="lua"
}

write_conf_dropin() {
  local drop="$HYPR_DIR/dotz.conf"
  local main="$HYPR_DIR/hyprland.conf"
  run mkdir -p "$HYPR_DIR"
  if [[ $DRY_RUN -eq 1 ]]; then
    info "[dry-run] write $drop and add fenced source line to $main"
    HYPR_MODE="conf"
    return
  fi
  cat > "$drop" << 'CONF'
# Generated by dotz/install.sh — edit freely or run dotz/uninstall.sh to remove.
$dotz_dir = ~/.config/quickshell/dotz
$dotz_ipc = qs -p $dotz_dir ipc call dotz

exec-once = $dotz_dir/scripts/start-dotz.sh

# Disable double animations on dotz layer surfaces
layerrule = noanim, ^dotz-.*

# Float & center all detached dotz / Quickshell windows (Settings, Task Manager, etc.)
windowrulev2 = float, class:^(org\.quickshell|quickshell|qs)$
windowrulev2 = center, class:^(org\.quickshell|quickshell|qs)$
windowrulev2 = float, title:^(dotz Settings|Task Manager)$
windowrulev2 = center, title:^(dotz Settings|Task Manager)$

# Keybinds (customize freely!)
bindr = SUPER, Super_L, exec, $dotz_ipc toggleLauncher
bind  = SUPER, V, exec, $dotz_ipc toggleClipboard
bind  = SUPER SHIFT, V, exec, $dotz_ipc toggleFavorites
bind  = SUPER, semicolon, exec, $dotz_ipc toggleEmoji
bind  = SUPER SHIFT, semicolon, exec, $dotz_ipc toggleEmoji
bind  = SUPER ALT, K, exec, $dotz_ipc toggleKaomoji
bind  = SUPER, equal, exec, $dotz_ipc toggleCalc
bind  = SUPER SHIFT, P, exec, $dotz_ipc toggleCommands
bind  = SUPER SHIFT, E, exec, $dotz_ipc toggleEditMode
bind  = SUPER, L, exec, $dotz_ipc lock
bind  = CTRL SHIFT, Escape, exec, $dotz_ipc toggleTaskManager
bindl = , XF86PowerOff, exec, $dotz_ipc togglePower
CONF

  if [[ -f "$main" ]]; then
    if grep -q ">>> dotz >>>" "$main"; then
      ok "hyprland.conf already wired to dotz.conf"
    else
      cat >> "$main" << 'EOF'

# >>> dotz >>>
source = ~/.config/hypr/dotz.conf
# <<< dotz <<<
EOF
      ok "Added fenced dotz source to $main"
    fi
  fi
  ok "Wrote $drop (float rules + keybinds + auto-start)"
  HYPR_MODE="conf"
}

if [[ $DO_HYPR -eq 0 ]]; then
  warn "Skipped Hyprland integration (--no-hypr). Add layer/window rules from README.md manually."
elif [[ -f "$HYPR_DIR/hyprland.lua" ]]; then
  write_lua_dropin
elif [[ -f "$HYPR_DIR/hyprland.conf" ]]; then
  write_conf_dropin
else
  warn "No existing hyprland.lua or hyprland.conf found in $HYPR_DIR"
  write_lua_dropin
fi

if [[ $DRY_RUN -eq 0 && -f "$MANIFEST" ]]; then
  sed -i "s/^hypr_mode=.*/hypr_mode=$HYPR_MODE/" "$MANIFEST"
fi

# ---------- ACT 5: Optional AI Depth Cutout Venv ----------
act 5 6 "Optional Depth Wallpaper AI Setup"

if [[ $DO_DEPTH_AI -eq 1 ]]; then
  VENV="$DOTZ_DATA_DIR/depth-venv"
  if [[ -x "$VENV/bin/python" ]]; then
    ok "AI venv already exists at $VENV"
  else
    run python3 -m venv "$VENV"
    run "$VENV/bin/pip" install --upgrade pip
    run "$VENV/bin/pip" install "rembg[cpu,cli]"
    ok "Installed rembg AI cutout backend into $VENV"
  fi
else
  info "Skipped (fast auto-edge cutouts work out of the box!)."
  info "Add AI fallback anytime with: ${C_CYAN}./install.sh --depth-ai${C_RST}"
fi

# ---------- ACT 6: Stage Clear! ----------
act 6 6 "STAGE CLEAR!"

if [[ $DO_LAUNCH -eq 1 && $DRY_RUN -eq 0 ]]; then
  if command -v qs >/dev/null 2>&1; then
    pkill -x qs >/dev/null 2>&1 || true
    nohup "$TARGET_SHELL/scripts/start-dotz.sh" >/dev/null 2>&1 &
    ok "Launched dotz!"
  else
    warn "Cannot launch: 'qs' not found in PATH."
  fi
fi

echo ""
echo "${C_GREEN}  +==================================================================+${C_RST}"
echo "${C_GREEN}  |${C_GOLD}   ★  STAGE CLEAR!  dotz is installed and ready to roll!  ★       ${C_GREEN}|${C_RST}"
echo "${C_GREEN}  +==================================================================+${C_RST}"
echo ""
echo "  ${C_BOLD}Start / Reload:${C_RST}  ${C_CYAN}$TARGET_SHELL/scripts/start-dotz.sh${C_RST}"
if [[ "$HYPR_MODE" != "none" ]]; then
  echo "  ${C_BOLD}Reload Hyprland:${C_RST} ${C_CYAN}hyprctl reload${C_RST}"
fi
if [[ "$MODE" == "link" ]]; then
  echo "  ${C_BOLD}Update later:${C_RST}    ${C_CYAN}cd $REPO_DIR && git pull${C_RST}"
fi
if [[ $BACKED_UP -eq 1 ]]; then
  echo "  ${C_BOLD}Backup saved:${C_RST}    ${C_CYAN}$BACKUP_DIR${C_RST}"
fi
echo "  ${C_BOLD}Uninstall:${C_RST}       ${C_CYAN}$REPO_DIR/uninstall.sh${C_RST}"
echo ""
echo "  ${C_GOLD}Quick Shortcuts:${C_RST} Super (Spotlight) • SUPER+V (Clipboard) • SUPER+; (Emoji)"
echo "                   SUPER+SHIFT+E (Widget Edit) • CTRL+SHIFT+Esc (Task Mgr)"
echo ""
