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
DO_DEPS=1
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
  --skip-deps       Check dependencies without auto-installing missing packages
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
    --skip-deps) DO_DEPS=0 ;;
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

# ---------- ACT 1: Universal Dependency Doctor & Auto-Installer ----------
act 1 6 "Checking & Installing System Dependencies"

MISSING_REQ=()
MISSING_OPT=()
MISSING_IDS=()

check_cmd() {
  local id="$1" cmd="$2" label="$3" req="$4"
  if command -v "$cmd" >/dev/null 2>&1; then
    ok "$label"
  elif [[ "$req" == "req" ]]; then
    fail "$label (missing)"
    MISSING_REQ+=("$cmd")
    MISSING_IDS+=("$id")
  else
    warn "$label (optional, missing)"
    MISSING_OPT+=("$cmd")
    MISSING_IDS+=("$id")
  fi
}

check_cmd "hyprland"      "hyprland"      "Hyprland compositor" req
check_cmd "quickshell"    "qs"            "Quickshell (qs)" req
check_cmd "python3"       "python3"       "Python 3" req
check_cmd "wl-clipboard"  "wl-copy"       "wl-clipboard (wl-copy / wl-paste)" req
check_cmd "pipewire"      "pw-play"       "PipeWire audio (pw-play)" req
check_cmd "playerctl"     "playerctl"     "playerctl (MPRIS media control)" opt
check_cmd "cava"          "cava"          "CAVA audio visualizer" opt
check_cmd "brightnessctl" "brightnessctl" "brightnessctl (backlight OSD)" opt
check_cmd "nm-applet"     "nm-applet"     "network-manager-applet (Wi-Fi tray)" opt

NEED_PY_IMGS=0
if command -v python3 >/dev/null 2>&1; then
  if python3 -c "import PIL, numpy" >/dev/null 2>&1; then
    ok "Python Pillow + NumPy (depth cutouts & link previews)"
  else
    warn "Python Pillow / NumPy (missing — needed for cutouts, palette & link icons)"
    MISSING_OPT+=("python-pillow/numpy")
    MISSING_IDS+=("python-pillow" "python-numpy")
    NEED_PY_IMGS=1
  fi
else
  MISSING_IDS+=("python-pillow" "python-numpy")
  NEED_PY_IMGS=1
fi

NEED_FONT=0
if command -v fc-list >/dev/null 2>&1 && fc-list | grep -qi "JetBrainsMono Nerd Font"; then
  ok "JetBrainsMono Nerd Font"
else
  warn "JetBrainsMono Nerd Font (missing — recommended for crisp UI text)"
  MISSING_OPT+=("jetbrains-mono-nerd")
  MISSING_IDS+=("nerd-font")
  NEED_FONT=1
fi

detect_pkg_mgr() {
  if command -v pacman >/dev/null 2>&1; then echo "pacman"
  elif command -v dnf >/dev/null 2>&1; then echo "dnf"
  elif command -v apt-get >/dev/null 2>&1; then echo "apt"
  elif command -v zypper >/dev/null 2>&1; then echo "zypper"
  elif command -v xbps-install >/dev/null 2>&1; then echo "xbps"
  elif command -v apk >/dev/null 2>&1; then echo "apk"
  else echo "unknown"
  fi
}

map_pkg() {
  local mgr="$1" id="$2"
  case "$mgr:$id" in
    pacman:hyprland)       echo "hyprland" ;;
    pacman:quickshell)     echo "quickshell" ;;
    pacman:python3)        echo "python" ;;
    pacman:python-pillow)  echo "python-pillow" ;;
    pacman:python-numpy)   echo "python-numpy" ;;
    pacman:wl-clipboard)   echo "wl-clipboard" ;;
    pacman:pipewire)       echo "pipewire" ;;
    pacman:playerctl)      echo "playerctl" ;;
    pacman:cava)           echo "cava" ;;
    pacman:brightnessctl)  echo "brightnessctl" ;;
    pacman:nm-applet)      echo "network-manager-applet" ;;
    pacman:nerd-font)      echo "ttf-jetbrains-mono-nerd" ;;

    dnf:hyprland)          echo "hyprland" ;;
    dnf:quickshell)        echo "quickshell" ;;
    dnf:python3)           echo "python3" ;;
    dnf:python-pillow)     echo "python3-pillow" ;;
    dnf:python-numpy)      echo "python3-numpy" ;;
    dnf:wl-clipboard)      echo "wl-clipboard" ;;
    dnf:pipewire)          echo "pipewire-utils" ;;
    dnf:playerctl)         echo "playerctl" ;;
    dnf:cava)              echo "cava" ;;
    dnf:brightnessctl)     echo "brightnessctl" ;;
    dnf:nm-applet)         echo "network-manager-applet" ;;
    dnf:nerd-font)         echo "" ;;

    apt:hyprland)          echo "hyprland" ;;
    apt:quickshell)        echo "" ;;
    apt:python3)           echo "python3" ;;
    apt:python-pillow)     echo "python3-pil" ;;
    apt:python-numpy)      echo "python3-numpy" ;;
    apt:wl-clipboard)      echo "wl-clipboard" ;;
    apt:pipewire)          echo "pipewire-bin" ;;
    apt:playerctl)         echo "playerctl" ;;
    apt:cava)              echo "cava" ;;
    apt:brightnessctl)     echo "brightnessctl" ;;
    apt:nm-applet)         echo "network-manager-gnome" ;;
    apt:nerd-font)         echo "" ;;

    zypper:hyprland)       echo "hyprland" ;;
    zypper:quickshell)     echo "quickshell" ;;
    zypper:python3)        echo "python3" ;;
    zypper:python-pillow)  echo "python3-Pillow" ;;
    zypper:python-numpy)   echo "python3-numpy" ;;
    zypper:wl-clipboard)   echo "wl-clipboard" ;;
    zypper:pipewire)       echo "pipewire-tools" ;;
    zypper:playerctl)      echo "playerctl" ;;
    zypper:cava)           echo "cava" ;;
    zypper:brightnessctl)  echo "brightnessctl" ;;
    zypper:nm-applet)      echo "NetworkManager-applet" ;;
    zypper:nerd-font)      echo "" ;;

    xbps:hyprland)         echo "hyprland" ;;
    xbps:quickshell)       echo "quickshell" ;;
    xbps:python3)          echo "python3" ;;
    xbps:python-pillow)    echo "python3-Pillow" ;;
    xbps:python-numpy)     echo "python3-numpy" ;;
    xbps:wl-clipboard)     echo "wl-clipboard" ;;
    xbps:pipewire)         echo "pipewire" ;;
    xbps:playerctl)        echo "playerctl" ;;
    xbps:cava)             echo "cava" ;;
    xbps:brightnessctl)    echo "brightnessctl" ;;
    xbps:nm-applet)        echo "network-manager-applet" ;;
    xbps:nerd-font)        echo "nerd-fonts-symbols-ttf" ;;

    apk:hyprland)          echo "hyprland" ;;
    apk:quickshell)        echo "quickshell" ;;
    apk:python3)           echo "python3" ;;
    apk:python-pillow)     echo "py3-pillow" ;;
    apk:python-numpy)      echo "py3-numpy" ;;
    apk:wl-clipboard)      echo "wl-clipboard" ;;
    apk:pipewire)          echo "pipewire-tools" ;;
    apk:playerctl)         echo "playerctl" ;;
    apk:cava)              echo "cava" ;;
    apk:brightnessctl)     echo "brightnessctl" ;;
    apk:nm-applet)         echo "network-manager-applet" ;;
    apk:nerd-font)         echo "" ;;
    *)                     echo "" ;;
  esac
}

install_missing_packages() {
  local mgr="$1"
  local pkgs=() unmapped=()
  local id p
  for id in "${MISSING_IDS[@]}"; do
    p="$(map_pkg "$mgr" "$id")"
    if [[ -n "$p" ]]; then pkgs+=("$p")
    else unmapped+=("$id")
    fi
  done

  if [[ ${#pkgs[@]} -gt 0 ]]; then
    local sudo_cmd=""
    [[ $EUID -ne 0 ]] && command -v sudo >/dev/null 2>&1 && sudo_cmd="sudo"
    info "Detected package manager: ${C_CYAN}${mgr}${C_RST}"
    info "Packages to install: ${C_GOLD}${pkgs[*]}${C_RST}"
    case "$mgr" in
      pacman)
        # Prefer pacman; if quickshell isn't in sync DB, fall back to yay/paru if installed
        local repo_pkgs=() aur_pkgs=()
        for p in "${pkgs[@]}"; do
          if pacman -Si "$p" >/dev/null 2>&1; then repo_pkgs+=("$p")
          else aur_pkgs+=("$p")
          fi
        done
        [[ ${#repo_pkgs[@]} -gt 0 ]] && run $sudo_cmd pacman -S --needed --noconfirm "${repo_pkgs[@]}"
        if [[ ${#aur_pkgs[@]} -gt 0 ]]; then
          if command -v paru >/dev/null 2>&1; then run paru -S --needed --noconfirm "${aur_pkgs[@]}"
          elif command -v yay >/dev/null 2>&1; then run yay -S --needed --noconfirm "${aur_pkgs[@]}"
          else warn "Install AUR packages manually: ${aur_pkgs[*]}"
          fi
        fi
        ;;
      dnf)    run $sudo_cmd dnf install -y "${pkgs[@]}" ;;
      apt)    run $sudo_cmd apt-get update && run $sudo_cmd apt-get install -y "${pkgs[@]}" ;;
      zypper) run $sudo_cmd zypper install -y "${pkgs[@]}" ;;
      xbps)   run $sudo_cmd xbps-install -Sy "${pkgs[@]}" ;;
      apk)    run $sudo_cmd apk add "${pkgs[@]}" ;;
      *)      warn "Unknown package manager — please install: ${pkgs[*]}" ;;
    esac
  fi

  # Handle distro-specific manual packages gracefully (e.g., Quickshell / Nerd Font)
  for id in "${unmapped[@]}"; do
    case "$id" in
      quickshell)
        warn "Quickshell is not in default $mgr repos — install from https://quickshell.org/ (or COPR errornointernet/quickshell on Fedora)." ;;
      nerd-font)
        warn "Install JetBrainsMono Nerd Font manually from https://www.nerdfonts.com/ (or ~/.local/share/fonts)." ;;
    esac
  done

  if [[ $NEED_FONT -eq 1 && $DRY_RUN -eq 0 ]] && command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f >/dev/null 2>&1 || true
  fi
}

if [[ ${#MISSING_IDS[@]} -gt 0 ]]; then
  PKG_MGR="$(detect_pkg_mgr)"
  echo ""
  if [[ $DO_DEPS -eq 0 ]]; then
    warn "Skipped auto-install (--skip-deps). Missing: ${MISSING_IDS[*]}"
  elif [[ "$PKG_MGR" == "unknown" ]]; then
    warn "Could not detect package manager. Install manually: ${MISSING_IDS[*]}"
  elif [[ $DRY_RUN -eq 1 ]]; then
    install_missing_packages "$PKG_MGR"
  elif confirm "Automatically install missing packages via ${PKG_MGR}?" "y"; then
    install_missing_packages "$PKG_MGR"
    echo ""
    info "Re-checking critical tools..."
    command -v qs >/dev/null 2>&1 && ok "Quickshell (qs) ready" || warn "Quickshell (qs) still missing"
    command -v hyprland >/dev/null 2>&1 && ok "Hyprland ready" || warn "Hyprland still missing"
    command -v wl-copy >/dev/null 2>&1 && ok "wl-clipboard ready" || warn "wl-clipboard still missing"
    [[ $NEED_PY_IMGS -eq 1 ]] && (python3 -c "import PIL, numpy" >/dev/null 2>&1 && ok "Pillow + NumPy ready" || warn "Pillow/NumPy still missing")
  else
    warn "Continuing without auto-installing missing packages."
  fi
else
  ok "All required and recommended dependencies are already installed!"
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

-- Native zero-spawn Hyprland GlobalShortcuts (0ms instant response — never drops presses!)
hl.bind("SUPER + A",                 hl.dsp.global("dotz:toggleLauncher"))
hl.bind("SUPER + V",                 hl.dsp.global("dotz:toggleClipboard"))
hl.bind("SUPER + SHIFT + V",         hl.dsp.global("dotz:toggleFavorites"))
hl.bind("SUPER + semicolon",         hl.dsp.global("dotz:toggleEmoji"))
hl.bind("SUPER + SHIFT + semicolon", hl.dsp.global("dotz:toggleEmoji"))
hl.bind("SUPER + ALT + K",           hl.dsp.global("dotz:toggleKaomoji"))
hl.bind("SUPER + equal",             hl.dsp.global("dotz:toggleCalc"))
hl.bind("SUPER + SHIFT + P",         hl.dsp.global("dotz:toggleCommands"))
hl.bind("SUPER + SHIFT + E",         hl.dsp.global("dotz:toggleEditMode"))
hl.bind("SUPER + L",                 hl.dsp.global("dotz:lock"))
hl.bind("CTRL + SHIFT + Escape",     hl.dsp.global("dotz:toggleTaskManager"))
hl.bind("XF86PowerOff",              hl.dsp.global("dotz:togglePower"), { locked = true })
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

# Native zero-spawn Hyprland GlobalShortcuts (0ms instant response — never drops presses!)
bind  = SUPER, A, global, dotz:toggleLauncher
bind  = SUPER, V, global, dotz:toggleClipboard
bind  = SUPER SHIFT, V, global, dotz:toggleFavorites
bind  = SUPER, semicolon, global, dotz:toggleEmoji
bind  = SUPER SHIFT, semicolon, global, dotz:toggleEmoji
bind  = SUPER ALT, K, global, dotz:toggleKaomoji
bind  = SUPER, equal, global, dotz:toggleCalc
bind  = SUPER SHIFT, P, global, dotz:toggleCommands
bind  = SUPER SHIFT, E, global, dotz:toggleEditMode
bind  = SUPER, L, global, dotz:lock
bind  = CTRL SHIFT, Escape, global, dotz:toggleTaskManager
bindl = , XF86PowerOff, global, dotz:togglePower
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
