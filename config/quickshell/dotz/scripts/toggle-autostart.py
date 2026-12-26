#!/usr/bin/env python3
"""Safely enable or disable an XDG autostart entry in ~/.config/autostart."""
import os
import shutil
import sys
import tempfile


def main() -> int:
    if len(sys.argv) != 4:
        print("usage: toggle-autostart.py <filename> <source-path> <0|1>", file=sys.stderr)
        return 2
    fn = os.path.basename(sys.argv[1].strip())
    src = sys.argv[2]
    enabled = sys.argv[3] == "1"
    if not fn or not fn.endswith(".desktop") or fn in (".", ".."):
        print("invalid desktop filename", file=sys.stderr)
        return 2

    xdg_cfg = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    dst_dir = os.path.join(xdg_cfg, "autostart")
    os.makedirs(dst_dir, exist_ok=True)
    dst = os.path.join(dst_dir, fn)

    if not os.path.exists(dst) and src and os.path.isfile(src):
        shutil.copyfile(src, dst)

    if os.path.isfile(dst):
        with open(dst, encoding="utf-8", errors="ignore") as f:
            lines = f.read().splitlines()
    else:
        lines = ["[Desktop Entry]"]

    out = [ln for ln in lines if not ln.startswith("Hidden=")]
    out.append("Hidden=" + ("false" if enabled else "true"))

    fd, tmp = tempfile.mkstemp(prefix=".dotz-autostart-", dir=dst_dir)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write("\n".join(out) + "\n")
        os.replace(tmp, dst)
    except Exception:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
