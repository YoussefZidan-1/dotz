#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTZ_DIR="$(dirname "$SCRIPT_DIR")"
REPO_DIR="$(cd "$DOTZ_DIR/../../.." && pwd)"
FAIL=0
TMP_DIR="$(mktemp -d -t dotz-check-XXXXXX)"
TMP_PROBE="$TMP_DIR/taskmgr-probe"
TMP_THEME="$TMP_DIR/dotz-theme"
TMP_DISCOVER="$TMP_DIR/dotz-discover"
TMP_VAULT="$TMP_DIR/dotz-vault"
TMP_PALETTE="$TMP_DIR/dotz-palette"
TMP_MASK="$TMP_DIR/dotz-mask"
TMP_CLIP="$TMP_DIR/dotz-clip"
TMP_LINK="$TMP_DIR/dotz-link"
cleanup_tmp_bins() {
    rm -rf "$TMP_DIR"
}
trap cleanup_tmp_bins EXIT

step() { printf "\n\033[1;34m==> %s\033[0m\n" "$1"; }
ok()   { printf "\033[1;32m  ✓ %s\033[0m\n" "$1"; }
err()  { printf "\033[1;31m  ✗ %s\033[0m\n" "$1"; FAIL=1; }

# 1. Strict C11 builds
step "C11 strict compile checks"
if gcc -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L \
    -o "$TMP_PROBE" "$DOTZ_DIR/scripts/taskmgr-probe/taskmgr-probe.c"; then
    ok "taskmgr-probe.c (-Wall -Wextra -Werror -Wpedantic)"
else
    err "taskmgr-probe.c failed strict compile"
fi

if gcc -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L \
    -o "$TMP_THEME" "$DOTZ_DIR/scripts/theme-engine/dotz-theme.c" -lm -lpng -ljpeg -lwebp; then
    ok "dotz-theme.c (-Wall -Wextra -Werror -Wpedantic)"
else
    err "dotz-theme.c failed strict compile"
fi

if gcc -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L \
    -o "$TMP_VAULT" "$DOTZ_DIR/scripts/dotz-vault/dotz-vault.c" -lsodium; then
    ok "dotz-vault.c (-Wall -Wextra -Werror -Wpedantic)"
else
    err "dotz-vault.c failed strict compile"
fi

if gcc -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L \
    -o "$TMP_PALETTE" "$DOTZ_DIR/scripts/extract-palette/dotz-palette.c" -lpng -ljpeg -lwebp -lm; then
    ok "dotz-palette.c (-Wall -Wextra -Werror -Wpedantic)"
else
    err "dotz-palette.c failed strict compile"
fi

if gcc -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L \
    -o "$TMP_MASK" "$DOTZ_DIR/scripts/depth-mask/dotz-mask.c" -lpng -ljpeg -lwebp -lm; then
    ok "dotz-mask.c (-Wall -Wextra -Werror -Wpedantic)"
else
    err "dotz-mask.c failed strict compile"
fi

if gcc -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L \
    -o "$TMP_CLIP" "$DOTZ_DIR/scripts/dotz-clip/dotz-clip.c" -lpng -ljpeg -lwebp -lsodium -lm; then
    ok "dotz-clip.c (-Wall -Wextra -Werror -Wpedantic)"
else
    err "dotz-clip.c failed strict compile"
fi

if gcc -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic \
    -o "$TMP_DISCOVER" "$DOTZ_DIR/scripts/dotz-discover/dotz-discover.c" -lm; then
    ok "dotz-discover.c (-Wall -Wextra -Werror -Wpedantic)"
    if "$TMP_DISCOVER" audit-colors "$DOTZ_DIR/colors"; then
        ok "Pure Color Theme Schema v2 & WCAG >= 4.5:1 gate passed"
    else
        err "Pure Color Theme Schema v2 / WCAG gate failed"
    fi
    if "$TMP_DISCOVER" validate-manifests "$DOTZ_DIR/plugins"; then
        ok "Plugin manifest validation gate passed"
    else
        err "Plugin manifest validation gate failed"
    fi
    # Zero UI plugins may import qs.modules!
    # --allow-components=mania is temporary until the 7 host modules in shell.qml move off qs.components
    # so components/ can move directly into plugins/ui/mania/components/.
    if "$TMP_DISCOVER" audit-isolation "$DOTZ_DIR" --allow-components=mania; then
        ok "Plugin isolation, core-leak & hex-leak gate passed"
    else
        err "Plugin isolation / leak gate failed"
    fi
else
    err "dotz-discover.c failed strict compile"
fi

if pkg-config --exists libcurl 2>/dev/null; then
    if gcc -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L \
        -o "$TMP_LINK" "$DOTZ_DIR/scripts/dotz-link/dotz-link.c" -lcurl -lpng -ljpeg -lwebp -lsodium -lm; then
        ok "dotz-link.c (-Wall -Wextra -Werror -Wpedantic)"
    else
        err "dotz-link.c failed strict compile"
    fi
else
    echo "  ! libcurl dev headers not found — skipping dotz-link.c check"
fi

# 2. JSON validation across all manifests & palettes
step "JSON manifest & theme validation"
python3 - "$DOTZ_DIR" <<'PY' || FAIL=1
import glob, json, os, sys
root = sys.argv[1]
patterns = [
    os.path.join(root, "colors", "*.json"),
    os.path.join(root, "plugins", "**", "*.json"),
]
files = sorted(set(p for pat in patterns for p in glob.glob(pat, recursive=True)))
for f in files:
    with open(f, "r", encoding="utf-8") as fh:
        json.load(fh)
print(f"  ✓ Validated {len(files)} JSON files")
PY

# 3. Shell & Python helper syntax checks
step "Helper script syntax checks"
if sh -n "$DOTZ_DIR/scripts/check-pam.sh" \
    && sh -n "$DOTZ_DIR/scripts/net-ctl.sh" \
    && bash -n "$DOTZ_DIR/scripts/launch-app.sh" \
    && bash -n "$DOTZ_DIR/scripts/build-native.sh" \
    && bash -n "$DOTZ_DIR/scripts/dotz-shot.sh" \
    && bash -n "$DOTZ_DIR/scripts/start-dotz.sh" \
    && bash -n "$DOTZ_DIR/scripts/dotz-diag.sh" \
    && { [ ! -f "$REPO_DIR/install.sh" ] || bash -n "$REPO_DIR/install.sh"; } \
    && { [ ! -f "$REPO_DIR/uninstall.sh" ] || bash -n "$REPO_DIR/uninstall.sh"; } \
    && python3 -m py_compile \
        "$DOTZ_DIR/scripts/toggle-autostart.py" \
        "$DOTZ_DIR/scripts/fetch-link-preview.py" \
        "$DOTZ_DIR/scripts/clip-helper.py" \
        "$DOTZ_DIR/scripts/extract-palette.py" \
        "$DOTZ_DIR/scripts/gen-depth-mask.py"; then
    ok "Shell scripts & Python helpers syntax OK"
    if [ -f "$REPO_DIR/install.sh" ]; then
        if grep -q 'theme/themes' "$REPO_DIR/install.sh"; then
            err "install.sh must not reference stale theme/themes/ path"
        elif grep -q 'pkill -x qs' "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh"; then
            err "install.sh/uninstall.sh must not run broad 'pkill -x qs'"
        elif ! grep -q 'colors' "$REPO_DIR/install.sh"; then
            err "install.sh should discover palettes from colors/"
        else
            ok "install.sh/uninstall.sh path & scoped-shutdown guards OK"
        fi
        if command -v shellcheck >/dev/null 2>&1; then
            if shellcheck -S warning "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh"; then
                ok "shellcheck install.sh uninstall.sh OK"
            else
                err "shellcheck reported warnings in install.sh/uninstall.sh"
            fi
        fi
    fi
else
    err "helper script syntax check failed"
fi

# 3b. Native CLI smoke checks & ASAN/UBSAN round-trip test for dotz-discover
step "Native CLI smoke tests"
DISCOVER_BIN="$TMP_DISCOVER"
THEME_BIN="$TMP_THEME"
PROBE_BIN="$TMP_PROBE"
[ -x "$DISCOVER_BIN" ] || DISCOVER_BIN="$DOTZ_DIR/scripts/dotz-discover/dotz-discover"
[ -x "$THEME_BIN" ] || THEME_BIN="$DOTZ_DIR/scripts/theme-engine/dotz-theme"
[ -x "$PROBE_BIN" ] || PROBE_BIN="$DOTZ_DIR/scripts/taskmgr-probe/taskmgr-probe"

if [ -x "$DISCOVER_BIN" ] \
    && "$DISCOVER_BIN" themes "$DOTZ_DIR/colors" "/nonexistent" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert isinstance(d,list) and len(d)>0' \
    && "$DISCOVER_BIN" plugins "$DOTZ_DIR/plugins" "/nonexistent" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert isinstance(d.get("ui"),list)' \
    && [ -x "$THEME_BIN" ] \
    && "$THEME_BIN" doctor | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("ok") is True and isinstance(d.get("targets"),list)' \
    && [ -x "$PROBE_BIN" ] \
    && "$PROBE_BIN" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert "processes" in d and ("cpu" in d or "mem" in d)'; then
    ok "dotz-discover, dotz-theme doctor, taskmgr-probe JSON smoke tests OK"
else
    err "native CLI smoke test failed"
fi

# Cross-file QML/JS contract audit (catches errors qmllint misses!)
python3 - "$DOTZ_DIR" <<'PY' || FAIL=1
import glob, os, re, sys
root = sys.argv[1]
qml_files = []
for dp, _, fns in os.walk(root):
    for fn in fns:
        if fn.endswith(".qml"):
            qml_files.append(os.path.join(dp, fn))

# 1. ShellState properties/functions/signals
ss_txt = open(os.path.join(root, "services", "ShellState.qml"), encoding="utf-8").read()
ss_members = set(re.findall(r"^\s*(?:readonly\s+)?property\s+\S+\s+(\w+)", ss_txt, re.M))
ss_members |= set(re.findall(r"^\s*function\s+(\w+)\s*\(", ss_txt, re.M))
ss_members |= set(re.findall(r"^\s*signal\s+(\w+)\s*\(", ss_txt, re.M))

# 2. utils/crypto.js, utils/clipUtils.js, utils/math.js exported functions
crypto_txt = open(os.path.join(root, "utils", "crypto.js"), encoding="utf-8").read()
crypto_fns = set(re.findall(r"^\s*function\s+(\w+)\s*\(", crypto_txt, re.M))
clip_txt = open(os.path.join(root, "utils", "clipUtils.js"), encoding="utf-8").read()
clip_fns = set(re.findall(r"^\s*function\s+(\w+)\s*\(", clip_txt, re.M))
math_txt = open(os.path.join(root, "utils", "math.js"), encoding="utf-8").read()
math_fns = set(re.findall(r"^\s*function\s+(\w+)\s*\(", math_txt, re.M))

# 3. Config.qml declared keys (strictly checks static string literals, allowing dynamic plugins.*)
cfg_txt = open(os.path.join(root, "theme", "Config.qml"), encoding="utf-8").read()
cfg_keys = set(re.findall(r'get\("([a-zA-Z0-9_]+\.[a-zA-Z0-9_]+)"', cfg_txt))
cfg_keys |= set(re.findall(r'setValue\("([a-zA-Z0-9_]+\.[a-zA-Z0-9_]+)"', cfg_txt))
# Also allow explicit keys from settingsRegistry.js + known ad-hoc keys persisted directly
reg_txt = open(os.path.join(root, "utils", "settingsRegistry.js"), encoding="utf-8").read()
cfg_keys |= set(re.findall(r'"([a-zA-Z0-9_]+\.[a-zA-Z0-9_]+)"', reg_txt))
cfg_keys |= {
    "bar.autoHide",
    "audio.boostEnabled",
    "capture.fps",
    "capture.audio",
    "capture.backend",
    "settings.windowWidth",
    "settings.windowHeight",
    "settings.lastSection",
    "settings.themeFilter",
    "taskmgr.windowWidth",
    "taskmgr.windowHeight",
}

errs = []
for f in sorted(qml_files):
    rel = os.path.relpath(f, root)
    txt = open(f, encoding="utf-8").read()
    for m in re.finditer(r"\bShellState\.(\w+)\b", txt):
        if m.group(1) not in ss_members:
            errs.append(f"{rel}: unknown ShellState.{m.group(1)}")
    for m in re.finditer(r"\bCrypto\.(\w+)\s*\(", txt):
        if m.group(1) not in crypto_fns:
            errs.append(f"{rel}: unknown Crypto.{m.group(1)}()")
    for m in re.finditer(r"\bClipUtils\.(\w+)\s*\(", txt):
        if m.group(1) not in clip_fns:
            errs.append(f"{rel}: unknown ClipUtils.{m.group(1)}()")
    for m in re.finditer(r"\bMathUtil\.(\w+)\s*\(", txt):
        if m.group(1) not in math_fns:
            errs.append(f"{rel}: unknown MathUtil.{m.group(1)}()")
    for m in re.finditer(r'Config\.(?:get|setValue)\("([a-zA-Z0-9_]+\.[a-zA-Z0-9_]+)"', txt):
        k = m.group(1)
        if not k.startswith("plugins.") and k not in cfg_keys:
            errs.append(f"{rel}: undeclared Config key '{k}'")
    for bm in re.finditer(r"Config\.setValues\s*\(\s*\{([^}]*)\}", txt, re.S):
        for km in re.finditer(r'"([a-zA-Z0-9_]+\.[a-zA-Z0-9_]+)"\s*:', bm.group(1)):
            k = km.group(1)
            if not k.startswith("plugins.") and k not in cfg_keys:
                errs.append(f"{rel}: undeclared Config key '{k}' in setValues")
    if re.search(r'runPowerAction\s*\(\s*"logout"', txt):
        errs.append(f"{rel}: forbidden runPowerAction(\"logout\") — use exitSession()")
    if re.search(r"\bd\.procs\b", txt):
        errs.append(f"{rel}: d.procs mismatch — taskmgr-probe emits d.processes")
    if re.search(r"cache:\s*true", txt):
        errs.append(f"{rel}: Image cache: true conflicts with QSG_TRANSIENT_IMAGES=1")

if errs:
    for e in errs:
        print(f"  ✗ contract: {e}")
    sys.exit(1)
print("  ✓ Cross-file QML/JS contract audit OK (ShellState, Crypto, ClipUtils, MathUtil, Config, logout, probe, cache)")
PY

# C11 vs Python taskmgr-probe schema parity test
if [ -x "$PROBE_BIN" ] && [ -f "$DOTZ_DIR/scripts/taskmgr-probe.py" ]; then
    if python3 - "$PROBE_BIN" "$DOTZ_DIR/scripts/taskmgr-probe.py" <<'PY'
import json, subprocess, sys
c_out = json.loads(subprocess.check_output([sys.argv[1]], text=True))
py_out = json.loads(subprocess.check_output([sys.executable, sys.argv[2]], text=True))
for key in ("cpuTotal", "cpuIdle", "mem", "processes", "diskUsage"):
    assert key in c_out, f"C probe missing {key}"
    assert key in py_out, f"Py probe missing {key}"
assert isinstance(c_out["processes"], list) and isinstance(py_out["processes"], list)
if c_out["processes"] and py_out["processes"]:
    for pk in ("pid", "name", "user", "status", "ticks", "memMb"):
        assert pk in c_out["processes"][0], f"C proc missing {pk}"
        assert pk in py_out["processes"][0], f"Py proc missing {pk}"
PY
    then
        ok "taskmgr-probe C11 vs Python schema parity OK"
    else
        err "taskmgr-probe C11 vs Python schema parity failed"
    fi
fi

# dotz-clip SIGPIPE/missing-binary resilience & dotz-theme --fast no-reload smoke tests
if [ -x "$TMP_CLIP" ] && [ -x "$TMP_THEME" ]; then
    _T_DIR="$(mktemp -d -t dotz-smoke-XXXXXX)"
    if PATH="$_T_DIR" "$TMP_CLIP" qr "$_T_DIR/qr.png" <<< "hello" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("ok") is False' \
        && mkdir -p "$_T_DIR/bin" "$_T_DIR/cfg/hypr" \
        && printf '#!/bin/sh\necho CALLED >> "%s/reload"\n' "$_T_DIR" > "$_T_DIR/bin/hyprctl" \
        && chmod +x "$_T_DIR/bin/hyprctl" \
        && printf '{"enabled":true,"syncHyprland":true,"reloadHypr":true,"syncGtk":false,"syncQt":false,"syncKvantum":false,"syncTerminals":false,"syncElectron":false,"syncBrowsers":false,"syncZed":false,"syncShellTools":false,"syncEditors":false,"syncFlatpak":false,"syncCursors":false,"syncKde":false}' > "$_T_DIR/settings.json" \
        && XDG_CONFIG_HOME="$_T_DIR/cfg" XDG_DATA_HOME="$_T_DIR/data" XDG_CACHE_HOME="$_T_DIR/cache" XDG_STATE_HOME="$_T_DIR/state" PATH="$_T_DIR/bin:$PATH" "$TMP_THEME" apply "$DOTZ_DIR/colors/mania-enhanced.json" "$_T_DIR/settings.json" --fast >/dev/null \
        && [ ! -f "$_T_DIR/reload" ]; then
        ok "dotz-clip SIGPIPE & dotz-theme --fast no-reload smoke tests OK"
    else
        err "dotz-clip SIGPIPE or dotz-theme --fast smoke test failed"
    fi
    rm -rf "$_T_DIR"
fi

# Depth cutout .rect.json sidecar smoke test
if [ -x "$DOTZ_DIR/scripts/depth-mask/dotz-mask" ]; then
    if python3 - "$DOTZ_DIR" <<'PY'
import json, os, subprocess, sys, tempfile
try:
    from PIL import Image, ImageDraw
except Exception:
    print("  ! Pillow not installed — skipping .rect.json smoke test")
    sys.exit(0)
dotz_dir = sys.argv[1]
with tempfile.TemporaryDirectory() as td:
    bg = os.path.join(td, "test.png")
    im = Image.new("RGB", (200, 200), (120, 200, 250))
    ImageDraw.Draw(im).rectangle([50, 50, 149, 149], fill=(220, 60, 60), outline=(10, 10, 10), width=4)
    im.save(bg)
    env = dict(os.environ, XDG_CACHE_HOME=td)
    r = subprocess.run([sys.executable, os.path.join(dotz_dir, "scripts", "gen-depth-mask.py"), bg, "--model", "flood", "--max-w", "200", "--max-h", "200"], env=env, capture_output=True, text=True)
    assert r.returncode == 0, r.stdout + r.stderr
    fg = json.loads(r.stdout)["fgPath"]
    rect = fg + ".rect.json"
    assert os.path.isfile(fg) and os.path.isfile(rect), f"Missing sidecar: {rect}"
PY
    then
        ok "Depth cutout .rect.json sidecar smoke test OK"
    else
        err "Depth cutout .rect.json sidecar smoke test failed"
    fi
fi

# Solo UI plugin isolation test: each UI plugin must validate & discover cleanly alone
if [ -x "$DISCOVER_BIN" ]; then
    _SOLO_FAIL=0
    for _pdir in "$DOTZ_DIR"/plugins/ui/*; do
        [ -d "$_pdir" ] || continue
        _pid="$(basename "$_pdir")"
        _SOLO_DIR="$(mktemp -d -t dotz-solo-XXXXXX)"
        mkdir -p "$_SOLO_DIR/ui"
        cp -a "$_pdir" "$_SOLO_DIR/ui/$_pid"
        if ! "$DISCOVER_BIN" validate-manifests "$_SOLO_DIR" >/dev/null \
            || ! "$DISCOVER_BIN" plugins "$_SOLO_DIR" "/nonexistent" | python3 -c 'import json,sys; pid=sys.argv[1]; d=json.load(sys.stdin); assert d.get("errors")==[], d.get("errors"); ui=d.get("ui",[]); assert len(ui)==1 and ui[0]["id"]==pid and ui[0]["entry"], ui' "$_pid"; then
            err "Solo UI plugin isolation failed for '$_pid'"
            _SOLO_FAIL=1
        fi
        rm -rf "$_SOLO_DIR"
    done
    if [ "$_SOLO_FAIL" -eq 0 ]; then
        ok "Each UI plugin validates & discovers cleanly in complete isolation"
    fi

    # Scaffold round-trip smoke test: freshly generated plugins must pass ALL gates out of the box!
    _SCAF_DIR="$(mktemp -d -t dotz-scaf-XXXXXX)"
    if "$DISCOVER_BIN" scaffold ui test-skin "$_SCAF_DIR" >/dev/null \
        && "$DISCOVER_BIN" scaffold colors test-pal "$_SCAF_DIR" >/dev/null \
        && "$DISCOVER_BIN" scaffold widget test-wid "$_SCAF_DIR" >/dev/null \
        && "$DISCOVER_BIN" audit-colors "$_SCAF_DIR/colors" >/dev/null \
        && "$DISCOVER_BIN" validate-manifests "$_SCAF_DIR/plugins" >/dev/null \
        && "$DISCOVER_BIN" audit-isolation "$_SCAF_DIR" >/dev/null; then
        ok "Scaffolded ui/colors/widget starters pass audit-colors, validate-manifests & audit-isolation"
    else
        err "Scaffold round-trip validation failed"
    fi
    rm -rf "$_SCAF_DIR"
fi

if command -v cc >/dev/null 2>&1; then
    _DD_ASAN="$(mktemp -t dotz-dd-asan-XXXXXX)"
    _DD_DIR="$(mktemp -d -t dotz-dd-test-XXXXXX)"
    if cc -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -fsanitize=address,undefined "$DOTZ_DIR/scripts/dotz-discover/dotz-discover.c" -lm -o "$_DD_ASAN" 2>/dev/null \
        && mkdir -p "$_DD_DIR/cfg/dotz" "$_DD_DIR/data/dotz" \
        && printf '{"format":"dotz-state","version":1,"config":{"u.json":"a\\u0001b\\u00e9\\uD83D\\uDE00"},"data":{}}' > "$_DD_DIR/bundle.json" \
        && XDG_CONFIG_HOME="$_DD_DIR/cfg" XDG_DATA_HOME="$_DD_DIR/data" "$_DD_ASAN" import-state "$_DD_DIR/bundle.json" >/dev/null \
        && python3 -c 'import sys; b=open(sys.argv[1],"rb").read(); assert b==b"a\x01b\xc3\xa9\xf0\x9f\x98\x80", repr(b)' "$_DD_DIR/cfg/dotz/u.json" \
        && printf '{"bad":true}' > "$_DD_DIR/bad.json" \
        && ! XDG_CONFIG_HOME="$_DD_DIR/cfg" XDG_DATA_HOME="$_DD_DIR/data" "$_DD_ASAN" import-state "$_DD_DIR/bad.json" >/dev/null 2>&1; then
        ok "dotz-discover ASAN/UBSAN + \\uXXXX round-trip + header guard OK"
    else
        err "dotz-discover ASAN/UBSAN test failed"
    fi
    rm -rf "$_DD_ASAN" "$_DD_DIR"

    # Additional ASAN/UBSAN smoke tests for vault, clip, mask, palette, link
    _ASAN_DIR="$(mktemp -d -t dotz-asan-all-XXXXXX)"
    _ASAN_OK=1
    if cc -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L -fsanitize=address,undefined "$DOTZ_DIR/scripts/dotz-vault/dotz-vault.c" -lsodium -o "$_ASAN_DIR/vault" 2>/dev/null; then
        printf '{"password":"pw","plaintext":"hello"}' | "$_ASAN_DIR/vault" encrypt | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["ok"] and d["cipher"]' || _ASAN_OK=0
    fi
    if cc -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L -fsanitize=address,undefined "$DOTZ_DIR/scripts/dotz-clip/dotz-clip.c" -lpng -ljpeg -lwebp -lsodium -lm -o "$_ASAN_DIR/clip" 2>/dev/null; then
        printf '[]' | XDG_DATA_HOME="$_ASAN_DIR/d" XDG_CACHE_HOME="$_ASAN_DIR/c" "$_ASAN_DIR/clip" prune >/dev/null || _ASAN_OK=0
    fi
    if cc -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L -fsanitize=address,undefined "$DOTZ_DIR/scripts/depth-mask/dotz-mask.c" -lpng -ljpeg -lwebp -lm -o "$_ASAN_DIR/mask" 2>/dev/null; then
        ! "$_ASAN_DIR/mask" "/nonexistent.png" "$_ASAN_DIR/out.png" 200 200 >/dev/null 2>&1 || _ASAN_OK=0
    fi
    if cc -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L -fsanitize=address,undefined "$DOTZ_DIR/scripts/extract-palette/dotz-palette.c" -lpng -ljpeg -lwebp -lm -o "$_ASAN_DIR/pal" 2>/dev/null; then
        "$_ASAN_DIR/pal" "/nonexistent.png" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert isinstance(d.get("palette"), list)' || _ASAN_OK=0
    fi
    if pkg-config --exists libcurl 2>/dev/null && cc -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -D_POSIX_C_SOURCE=200809L -fsanitize=address,undefined "$DOTZ_DIR/scripts/dotz-link/dotz-link.c" -lcurl -lpng -ljpeg -lwebp -lsodium -lm -o "$_ASAN_DIR/link" 2>/dev/null; then
        DOTZ_LINK_PREVIEW_DISABLE=1 "$_ASAN_DIR/link" --json "https://example.com" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("ok") is False' || _ASAN_OK=0
    fi
    if [ "$_ASAN_OK" -eq 1 ]; then
        ok "dotz-vault, dotz-clip, dotz-mask, dotz-palette, dotz-link ASAN/UBSAN smoke tests OK"
    else
        err "One or more native helper ASAN/UBSAN smoke tests failed"
    fi
    rm -rf "$_ASAN_DIR"
fi

# 4. Pure-JS utility unit tests via Node.js
step "JS utility unit tests"
if command -v node >/dev/null 2>&1; then
    node - "$DOTZ_DIR/utils" <<'JS' || FAIL=1
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const utilsDir = process.argv[2];

function loadPragmaLib(file) {
    const src = fs.readFileSync(path.join(utilsDir, file), "utf8").replace(/^\.pragma library\s*/m, "");
    const ctx = vm.createContext({ console, Math, Date, Number, String, Array, Object, RegExp, JSON, isFinite, isNaN, parseInt, parseFloat, escape, unescape, encodeURIComponent, decodeURIComponent });
    vm.runInContext(src, ctx, { filename: file });
    return ctx;
}

// math.js
const m = loadPragmaLib("math.js");
assert.strictEqual(m.evalMath("2 + 3 * 4"), "14");
assert.strictEqual(m.evalMath("15% of 240"), "36");
assert.strictEqual(m.evalMath("sqrt(144)"), "12");
assert.strictEqual(m.evalMath("0xff"), "255");
assert.strictEqual(m.evalMath("1 / 0"), null);
assert.strictEqual(m.looksLikeMath("hello"), false);
assert.strictEqual(m.looksLikeMath("2*(3+4)"), true);
assert.strictEqual(m.evalMath("100 km to mi"), "62.1371192237 mi");
assert.strictEqual(m.evalMath("0 c to f"), "32 °F");
assert.strictEqual(m.evalMath("212 f to c"), "100 °C");
assert.strictEqual(m.evalMath("5 gb in mb"), "5120 mb");
assert.strictEqual(m.looksLikeMath("100 km to mi"), true);
assert.strictEqual(m.evalMath("100 + 50% 7"), "101");
assert.strictEqual(m.evalMath("100 - 15%"), "85");
assert.strictEqual(m.evalMath("200 + 10%"), "220");
assert.strictEqual(m.evalMath("50 % 7"), "1");

// fuzzy.js
const f = loadPragmaLib("fuzzy.js");
const toks = f.tokenize("firefox web browser");
assert(f.scoreAll(["ff"], "firefox web browser", toks) > 0 || f.scoreAll(["firefx"], "firefox web browser", toks) > 0);
assert.strictEqual(f.scoreAll(["zzzzzz"], "firefox", f.tokenize("firefox")), 0);

// crypto.js
const c = loadPragmaLib("crypto.js");
assert.strictEqual(c.sha256("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
assert.strictEqual(c.randomSalt(""), ""); // NEVER falls back to Math.random()!
assert.strictEqual(c.randomSalt("0123456789abcdef0123456789abcdef").length, 32);
const key = c.stretchKey("pw123", "0123456789abcdef0123456789abcdef", 100);
const enc = c.encryptText("top secret", key, "abcdef0123456789abcdef0123456789");
assert.strictEqual(c.decryptText(enc.cipherHex, key, "abcdef0123456789abcdef0123456789", enc.macHex), "top secret");
assert.strictEqual(c.decryptText(enc.cipherHex, key, "abcdef0123456789abcdef0123456789", "badmac"), null);

// barWidgets.js
const bw = loadPragmaLib("barWidgets.js");
assert.strictEqual(bw.mediaClickAction(true, false), "soundTest");
assert.strictEqual(bw.mediaClickAction(false, true), "toggle");
assert.strictEqual(bw.mediaClickAction(false, false), "popup");
assert.strictEqual(JSON.stringify(bw.workspaceFlags("icon", "file:///a.png")), JSON.stringify({ showIcon: true, showNum: false }));
assert.strictEqual(JSON.stringify(bw.workspaceFlags("halfIcon", "file:///a.png")), JSON.stringify({ showIcon: true, showNum: true }));
assert.strictEqual(JSON.stringify(bw.workspaceFlags("icon", "")), JSON.stringify({ showIcon: false, showNum: true }));

// chromeContract.js
const cc = loadPragmaLib("chromeContract.js");
const px = cc.resolve({ chrome: { style: "pixel", slant: 0 } });
assert.strictEqual(px.style, "pixel");
assert.strictEqual(px.surfaceStyle, "bevel");
assert.strictEqual(px.toggleStyle, "switch");
assert.strictEqual(px.sliderStyle, "bevel");
assert.strictEqual(px.motionProfile, "crisp");
const def = cc.resolve({});
assert.strictEqual(def.style, "mania");
assert.strictEqual(def.surfaceStyle, "slanted");
assert.strictEqual(def.toggleStyle, "pill");
assert.strictEqual(cc.resolve({ chrome: { style: "glass" } }).surfaceStyle, "glass");
assert.strictEqual(cc.resolve({ chrome: { style: "flat" } }).surfaceStyle, "flat");

// widgetRegistry.js (v2 schema engine)
const wr = loadPragmaLib("widgetRegistry.js");
assert.strictEqual(wr.isKind("cava_bars", "cava"), true);
assert.strictEqual(wr.isKind("music_card", "music"), true);
assert.strictEqual(wr.isKind("full", "clock"), true);
assert.strictEqual(wr.rendererFor("cava_wave"), "builtin:cava");
assert.strictEqual(wr.rendererFor("music_vinyl"), "builtin:music");
assert.strictEqual(wr.rendererFor("text_label"), "builtin:text");
assert.strictEqual(wr.rendererFor("image_sticker"), "builtin:image");
assert.strictEqual(wr.hasCapability("cava_bars", "directResize"), true);
assert.strictEqual(wr.hasCapability("full", "directResize"), false);
assert.strictEqual(wr.hasCapability("music_card", "interactive"), true);
assert.strictEqual(wr.hitZFor("music_card"), 5);
assert.strictEqual(wr.hitZFor("full"), 100);
// Minimal per-type defaults (NO cross-type field pollution!)
const clkDef = wr.defaultsFor("full");
assert.strictEqual(clkDef.showDate, true);
assert.strictEqual(clkDef.barCount, undefined);
assert.strictEqual(clkDef.showArt, undefined);
const cavDef = wr.defaultsFor("cava_bars");
assert.strictEqual(cavDef.barCount, 24);
assert.strictEqual(cavDef.showDate, undefined);
// Type-specific overrides (cava_radial)
assert.strictEqual(JSON.stringify(wr.defaultSizeFor("cava_radial")), JSON.stringify({ width: 260, height: 260 }));
assert.strictEqual(JSON.stringify(wr.defaultSizeFor("cava_bars")), JSON.stringify({ width: 560, height: 132 }));
assert.strictEqual(wr.previewScaleFor("cava_radial"), 0.25);
assert.strictEqual(wr.previewScaleFor("music_card"), 0.42);
// Manifest validation catches bad schemas cleanly
assert.strictEqual(wr.validate({ id: "bad!" }).ok, false);
assert.strictEqual(wr.validate({ id: "noentry", renderer: "plugin" }).ok, false);
assert.strictEqual(wr.validate({ id: "badslider", schema: [{ key: "x", type: "slider", min: 10, max: 5 }] }).ok, false);
assert.strictEqual(wr.validate({ id: "badchoice", schema: [{ key: "c", type: "choice", choices: [] }] }).ok, false);
// Plugin registration + normalize + clamping + visibleWhen + sparse diff + unregister
assert.strictEqual(wr.registerWidget({
    id: "weather",
    prefix: "weather_",
    label: "Weather",
    entry: "/tmp/Weather.qml",
    capabilities: { needsCava: false, defaultWidth: 300, defaultHeight: 110, previewScale: 0.4 },
    schema: [
        { key: "unit", type: "choice", default: "c", choices: ["c", "f"] },
        { key: "refreshMin", type: "slider", min: 5, max: 120, step: 5, default: 15 },
        { key: "showWind", type: "toggle", default: false },
        { key: "windColor", type: "color", default: "#4CD8FF", visibleWhen: { showWind: true } },
        { key: "city", type: "text", default: "Cairo" }
    ]
}), true);
assert.strictEqual(wr.isKind("weather_mini", "weather"), true);
assert.strictEqual(wr.rendererFor("weather_mini"), "plugin");
assert.strictEqual(wr.knobTitleFor("weather_mini"), "WEATHER KNOB");
assert.strictEqual(wr.defaultsFor("weather_mini").city, "Cairo");
const norm = wr.normalize({ id: "w1", type: "weather_mini", unit: "kelvin", refreshMin: 999, showWind: 1, windColor: "nothex" });
assert.strictEqual(norm.unit, "c");
assert.strictEqual(norm.refreshMin, 120);
assert.strictEqual(norm.showWind, true);
assert.strictEqual(norm.windColor, "#4CD8FF");
assert.strictEqual(wr.evalCondition({ showWind: true }, { showWind: false }), false);
assert.strictEqual(wr.evalCondition({ showWind: true }, { showWind: true }), true);
assert.strictEqual(wr.evalCondition({ mode: ["a", "b"] }, { mode: "b" }), true);
assert.strictEqual(wr.evalCondition({ mode: { neq: "off" }, val: { gt: 2 } }, { mode: "on", val: 5 }), true);
const diff = wr.diffFromDefaults(norm);
assert.strictEqual(diff.refreshMin, 120);
assert.strictEqual(diff.city, undefined); // default omitted in sparse diff!
assert.strictEqual(wr.unregisterWidget("weather"), true);
assert.strictEqual(wr.pluginManifests().length, 0);

// Validate every real drop-in widget manifest in plugins/widgets/*/manifest.json
const wDir = path.join(path.dirname(utilsDir), "plugins", "widgets");
if (fs.existsSync(wDir)) {
    for (const name of fs.readdirSync(wDir)) {
        const mf = path.join(wDir, name, "manifest.json");
        if (!fs.existsSync(mf)) continue;
        const raw = JSON.parse(fs.readFileSync(mf, "utf8"));
        raw.entry = raw.entry ? path.join(wDir, name, raw.entry) : "";
        const res = wr.validate(raw);
        assert.strictEqual(res.ok, true, "Invalid widget plugin " + name + ": " + res.errors.join("; "));
        assert.strictEqual(wr.registerWidget(raw), true);
        assert.strictEqual(wr.rendererFor(raw.id), "plugin");
    }
}

// clipUtils.js
const cu = loadPragmaLib("clipUtils.js");
assert.strictEqual(cu.detectType("https://github.com/foo/bar"), "url");
assert.strictEqual(cu.detectType("#ff5733"), "color");
assert.strictEqual(cu.detectType("rgb(10, 20, 30)"), "color");
assert.strictEqual(cu.detectType("user@example.com"), "email");
assert.strictEqual(cu.detectType('{"a":1,"b":2}'), "json");
assert.strictEqual(cu.detectType("/home/zidan/file.txt"), "path");
assert.strictEqual(cu.parseColor("#f0c").hex, "#FF00CC");
assert.strictEqual(cu.parseColor("#4CD8FF").rgb, "rgb(76, 216, 255)");
assert.strictEqual(cu.parseColor("hsl(0, 100%, 50%)").hex, "#FF0000");
assert.strictEqual(cu.parseColor("not-a-color"), null);
assert.strictEqual(cu.isSensitiveText("sk-proj-abcdefghijklmnopqrstuvwxyz123456"), true);
assert.strictEqual(cu.isSensitiveText("ghp_1234567890abcdefghijklmnop"), true);
assert.strictEqual(cu.isSensitiveText("hello world"), false);
assert.strictEqual(cu.transformText("clean_url", "https://example.com/p?id=42&utm_source=x&fbclid=abc#top"), "https://example.com/p?id=42#top");
assert.strictEqual(cu.transformText("b64_decode", cu.transformText("b64_encode", "dotz 🚀")), "dotz 🚀");
assert.strictEqual(cu.transformText("json_mini", '{ "a": 1, "b": [2, 3] }'), '{"a":1,"b":[2,3]}');
assert.strictEqual(cu.transformText("title", "hello world"), "Hello World");
assert.strictEqual(cu.formatBytes(1536), "1.5 KB");

// colorMath.js
const cm = loadPragmaLib("colorMath.js");
assert.strictEqual(cm.normalizeHex("#abc"), "#AABBCC");
assert.strictEqual(cm.isDark("#11131A"), true);
assert.strictEqual(cm.isDark("#F4F7FC"), false);
assert.ok(cm.contrastRatio("#000000", "#FFFFFF") > 20.5);
assert.ok(cm.contrastRatio(cm.bestOn("#F8D000", "#11131A", "#F4F7FC"), "#F8D000") >= 4.5);
assert.ok(cm.contrastRatio(cm.ensureContrast("#666666", "#11131A", 4.5), "#11131A") >= 4.5);
assert.strictEqual(cm.pickColor({ bg: "#123456" }, "bg", "#000000"), "#123456");
assert.strictEqual(cm.pickColor({ canvas: "#654321" }, "bg", "#000000"), "#654321");
const bv = cm.deriveBevels("#C6C6C6", "#8B8B8B");
assert.ok(cm.luminance(bv.bevelLight) > cm.luminance("#C6C6C6"));
assert.ok(cm.luminance(bv.bevelDark) < cm.luminance("#C6C6C6"));

// calendar.js
const cal = loadPragmaLib("calendar.js");
assert.strictEqual(cal.isLeapYear(2024), true);
assert.strictEqual(cal.isLeapYear(2025), false);
assert.strictEqual(cal.isLeapYear(1900), false);
assert.strictEqual(cal.isLeapYear(2000), true);
assert.strictEqual(cal.daysInMonth(2024, 1), 29);
assert.strictEqual(cal.daysInMonth(2025, 1), 28);
assert.strictEqual(cal.dayOfYear(2024, 11, 31), 366);
assert.strictEqual(cal.dayOfYear(2025, 11, 31), 365);
assert.strictEqual(cal.buildMonthGrid(2026, 0, new Date(2026, 0, 15)).length, 42);
assert.strictEqual(cal.stepMonth(2025, 11, 1).year, 2026);
assert.strictEqual(cal.stepMonth(2025, 11, 1).month0, 0);

// New clipUtils.js helpers (JWT, epoch, query params, sort/dedupe, diff, secrets, WCAG)
assert.strictEqual(cu.isSensitiveText("glpat-1234567890abcdefghijklmnop"), true);
assert.strictEqual(cu.isSensitiveText("postgres://user:secret@localhost/db"), true);
const fakeJwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJkb3R6IiwiZXhwIjoyMDAwMDAwMDAwfQ.sig1234567890123456";
assert.strictEqual(cu.detectType(fakeJwt), "jwt");
assert.strictEqual(cu.decodeJwt(fakeJwt).alg, "HS256");
assert.strictEqual(cu.parseEpoch("1766924400").isMs, false);
assert.ok(typeof cu.parseEpoch("1766924400").iso === "string" && cu.parseEpoch("1766924400").iso.length > 0);
assert.strictEqual(cu.parseQueryParams("https://x.com/a?utm_source=t&id=7").length, 2);
assert.strictEqual(cu.buildUrlWithoutParams("https://x.com/a?utm_source=t&id=7", { utm_source: true }), "https://x.com/a?id=7");
assert.strictEqual(cu.transformText("sort_lines", "c\na\nb"), "a\nb\nc");
assert.strictEqual(cu.transformText("dedupe_lines", "a\nb\na\nc"), "a\nb\nc");
assert.strictEqual(cu.transformText("strip_md", "# Hello **world** [link](https://x.com)"), "Hello world link");
const diffRes = cu.computeLineDiff("a\nb\nc", "a\nx\nc");
assert.ok(diffRes.some(r => r.op === "del" && r.text === "b") && diffRes.some(r => r.op === "add" && r.text === "x"));
assert.strictEqual(cu.wcagBadges(cu.parseColor("#000000")).whiteTag, "AAA");
assert.strictEqual(cu.colorShades(cu.parseColor("#4CD8FF")).length, 5);

// snippets.js
const sn = loadPragmaLib("snippets.js");
const expanded = sn.expand("Hi {{year}} {{clipboard}} {{uuid}}", { now: new Date(2026, 11, 28, 17, 30), clipboard: "dotz" });
assert.ok(expanded.startsWith("Hi 2026 dotz ") && expanded.length > 40);

// nlpQuick.js
const nlp = loadPragmaLib("nlpQuick.js");
assert.strictEqual(nlp.evalNlp("15% off 240").value, "204");
assert.strictEqual(nlp.evalNlp("20% tip on 85").value, "102");
assert.strictEqual(nlp.evalNlp("split 140 by 4").value, "35");
assert.strictEqual(nlp.evalNlp("1920x1080 aspect").value, "16:9");
assert.strictEqual(nlp.evalNlp("2h 35m in minutes").value, "155 min");
assert.strictEqual(nlp.evalNlp("0b101101 in hex").value, "0x2D");
assert.strictEqual(nlp.evalNlp("remind me in 20m to test").minutes, 20);
assert.strictEqual(nlp.evalNlp("alarm at 07:30 wake").hour, 7);
assert.strictEqual(nlp.evalNlp("days until 2027-01-01", new Date(2026, 11, 28)).value, "4");
assert.strictEqual(nlp.evalNlp("what is half of 350?").value, "175");
assert.strictEqual(nlp.evalNlp("avg 10, 20, 30, 40").value, "25");
assert.strictEqual(nlp.evalNlp("is 97 prime").value, "YES");
assert.strictEqual(nlp.evalNlp("factors of 84").value, "2 × 2 × 3 × 7");
assert.strictEqual(nlp.evalNlp("gcd 48 18").value, "6");
assert.strictEqual(nlp.evalNlp("lcm 12 18").value, "36");
assert.strictEqual(nlp.evalNlp("percent change 120 to 150").value, "+25%");
assert.strictEqual(nlp.evalNlp("loan 20000 at 6% for 5 years").value, "386.66");
assert.strictEqual(nlp.evalNlp("bmi 75 180").title.includes("Healthy"), true);
assert.strictEqual(nlp.evalNlp("quad 1 -5 6").value, "3, 2");
assert.strictEqual(nlp.evalNlp("download 50gb at 100mbps").value, "1h 6m");
assert.strictEqual(nlp.evalNlp("chmod 755").value, "rwxr-xr-x");
assert.strictEqual(nlp.evalNlp("chmod rwxr-xr--").value, "754");
assert.strictEqual(nlp.evalNlp("cidr /24").value, "255.255.255.0");
assert.strictEqual(nlp.evalNlp("http 418").value, "418 I'm a teapot");
assert.strictEqual(nlp.evalNlp("roman 2026").value, "MMXXVI");
assert.strictEqual(nlp.evalNlp("MMXXVI to dec").value, "2026");
assert.strictEqual(nlp.evalNlp("1920x1080 rgba").value, "7.9102 MB");
assert.strictEqual(nlp.evalNlp("speed of light").value, "299792458 m/s");
assert.strictEqual(nlp.evalNlp("random words here"), null);

// math.js new functions & units
const mth = loadPragmaLib("math.js");
assert.strictEqual(mth.evalMath("7!"), "5040");
assert.strictEqual(mth.evalMath("cbrt(27)"), "3");
assert.strictEqual(mth.evalMath("2cbrt(27)"), "6");
assert.strictEqual(mth.evalMath("log2(1024)"), "10");
assert.strictEqual(mth.evalMath("2log2(8)"), "6");
assert.strictEqual(mth.evalMath("exp(0)"), "1");
assert.ok(mth.evalMath("100 km/h to mph").startsWith("62.13"));
assert.strictEqual(mth.evalMath("1000 ml to l"), "1 l");
assert.strictEqual(mth.evalMath("1 atm to kpa"), "101.325 kpa");

// fuzzy.js acronym bonus
const fz = loadPragmaLib("fuzzy.js");
assert.ok(fz.scoreAll(["vsc"], "visual studio code", fz.tokenize("Visual Studio Code")) >= 90);
assert.ok(fz.scoreAll(["tm"], "task manager", fz.tokenize("Task Manager")) >= 90);

console.log("  ✓ math.js, fuzzy.js, crypto.js, barWidgets.js, chromeContract.js, widgetRegistry.js, clipUtils.js, colorMath.js, calendar.js, snippets.js, nlpQuick.js passed");
JS
else
    echo "  ! node not found — skipping JS unit tests"
fi

# 4. qmllint sweep
step "qmllint sweep"
if command -v qmllint >/dev/null 2>&1; then
    if qmllint \
        "$DOTZ_DIR"/services/*.qml \
        "$DOTZ_DIR"/theme/*.qml \
        "$DOTZ_DIR"/components/*.qml \
        "$DOTZ_DIR"/core/kit/*.qml \
        "$DOTZ_DIR"/core/behaviors/*.qml \
        "$DOTZ_DIR"/core/surfaces/*.qml \
        "$DOTZ_DIR"/plugins/ui/*/*.qml \
        "$DOTZ_DIR"/plugins/ui/*/bar/*.qml \
        "$DOTZ_DIR"/plugins/ui/*/controlcenter/*.qml \
        "$DOTZ_DIR"/plugins/ui/*/launcher/*.qml \
        "$DOTZ_DIR"/plugins/ui/*/components/*.qml \
        "$DOTZ_DIR"/plugins/widgets/*/*.qml \
        "$DOTZ_DIR"/modules/*.qml \
        "$DOTZ_DIR"/modules/lock/*.qml \
        "$DOTZ_DIR"/modules/depth/*.qml \
        "$DOTZ_DIR"/modules/depth/inspector/*.qml \
        "$DOTZ_DIR"/modules/taskmgr/*.qml \
        "$DOTZ_DIR"/modules/settings/*.qml; then
        ok "qmllint clean (0 warnings/errors)"
    else
        err "qmllint reported issues"
    fi
else
    echo "  ! qmllint not found — skipping QML lint"
fi

printf "\n"
if [ "$FAIL" -eq 0 ]; then
    printf "\033[1;32mALL CHECKS PASSED!\033[0m\n"
else
    printf "\033[1;31mSOME CHECKS FAILED!\033[0m\n"
fi
exit "$FAIL"
