#!/usr/bin/env python3
"""One-shot foreground subject cutout generator for dotz Depth Wallpaper.

Prints a single JSON line on stdout:
  {"ok": true, "fgPath": "/path/to/fg.png", "source": "sidecar|cache|auto-edge|rembg"}
  {"ok": false, "error": "...", "hint": "..."}

Default `--model auto` combines the best of both worlds for ANY wallpaper:
  1) If the wallpaper already has a smooth/gradient/solid backdrop with crisp
     foreground boundaries (cartoons, anime, vector/flat art, studio shots),
     uses a pure color-aware border flood-fill directly in NumPy (< 1s, 0 MB ML
     model, 100% native-resolution razor-sharp edges, never confuses matching
     subject colors inside dark outlines!).
  2) Otherwise (real photos, portraits, busy landscapes, hair/fur), runs the
     best laptop-friendly neural matting model: `birefnet-general-lite`.

Zero resident RAM: runs once per wallpaper change, caches by SHA-256 + model,
and caps dimensions to match the monitor so Qt never decodes huge 4K/8K PNGs.
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from collections import deque

try:
    import numpy as np
    HAS_NP = True
except Exception:
    HAS_NP = False

try:
    from PIL import Image
    HAS_PIL = True
except Exception:
    HAS_PIL = False


INSTALL_HINT = (
    "python3 -m venv ~/.local/share/dotz-venv && "
    "~/.local/share/dotz-venv/bin/pip install 'rembg[cpu,cli]'"
)


def emit(payload: dict) -> None:
    print(json.dumps(payload), flush=True)


def find_sidecar(bg_path: str):
    """Allow manual pre-made transparent foreground PNGs placed next to the wallpaper."""
    base, _ = os.path.splitext(bg_path)
    for cand in (base + ".fg.png", base + "_fg.png", base + "-fg.png"):
        if os.path.isfile(cand) and os.path.getsize(cand) > 0:
            return cand
    return None


def resize_rgba_cap(im, max_w: int, max_h: int):
    w, h = im.size
    if max_w > 0 and max_h > 0 and (w > max_w or h > max_h):
        scale = min(max_w / w, max_h / h)
        nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
        return im.resize((nw, nh), Image.Resampling.LANCZOS)
    return im


def try_auto_edge_cutout(bg_path: str, out_path: str, max_w: int, max_h: int) -> bool:
    """General-purpose color-aware border flood-fill for illustrations, cartoons,
    vector art, and clean studio-backdrop images (zero hardcoded colors/coords!).

    Returns True only when:
      - Border edges are predominantly smooth (low local pixel-to-pixel gradient)
      - Flood-fill cleanly removes a plausible backdrop fraction (14%..84%)
      - Most of the cut boundary sits on real high-contrast / ink edges
    """
    if not (HAS_PIL and HAS_NP):
        return False
    try:
        im = Image.open(bg_path).convert("RGBA")
        # Keep genuine existing transparency intact (at least 12% actually transparent!)
        a_arr = np.array(im)[:, :, 3]
        if float((a_arr < 20).mean()) >= 0.12 and int(a_arr.max()) > 235:
            im = resize_rgba_cap(im, max_w, max_h)
            im.save(out_path, format="PNG", optimize=True)
            return True

        im = resize_rgba_cap(im, max_w, max_h)
        arr = np.array(im)
        h, w = arr.shape[:2]
        if h < 64 or w < 64:
            return False

        rgb = arr[:, :, :3].astype(np.int16)
        r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]

        # 1) Check top row smoothness — busy photos fail fast and go to BiRefNet!
        top_diff = np.abs(rgb[0, 1:, :] - rgb[0, :-1, :]).sum(axis=1)
        if float(np.median(top_diff)) > 10.0 or float(np.mean(top_diff < 18)) < 0.80:
            return False

        # Compute per-pixel RGB step gradient magnitude (vectorized, fast!)
        grad = np.zeros((h, w), dtype=np.int16)
        gx = np.abs(rgb[:, 1:, :] - rgb[:, :-1, :]).sum(axis=2)
        gy = np.abs(rgb[1:, :, :] - rgb[:-1, :, :]).sum(axis=2)
        grad[:, 1:] = np.maximum(grad[:, 1:], gx)
        grad[:, :-1] = np.maximum(grad[:, :-1], gx)
        grad[1:, :] = np.maximum(grad[1:, :], gy)
        grad[:-1, :] = np.maximum(grad[:-1, :], gy)

        # Dark neutral ink outline barrier (never blocks vivid saturated gradients!)
        max_c = np.maximum(np.maximum(r, g), b)
        min_c = np.minimum(np.minimum(r, g), b)
        sat = max_c - min_c
        is_ink = (max_c < 90) & (sat < 55)

        # Check if the top border is dominated by a smooth backdrop & measure ink presence
        ink_ratio = float(is_ink.mean())
        if ink_ratio < 0.004:
            # No crisp outline art detected — better handled by BiRefNet!
            return False

        # 2) Color-continuous border flood-fill: step strictly across smooth pixels
        #    (grad <= 28) OR small neighbor delta (stops sharply at ink & subject edges!)
        #    Do NOT seed the bottom row since foreground ledges/subjects sit there.
        visited = np.zeros((h, w), dtype=bool)
        bg = np.zeros((h, w), dtype=bool)
        q = deque()

        def try_seed(y, x):
            if 0 <= y < h and 0 <= x < w and not visited[y, x] and not is_ink[y, x]:
                if grad[y, x] <= 24:
                    visited[y, x] = True
                    q.append((y, x))

        # Top edge + left/right edges (stop just above bottom 8% margin where ledges sit)
        for x in range(0, w, 2):
            try_seed(0, x)
        for y in range(0, int(h * 0.92), 2):
            try_seed(y, 0)
            try_seed(y, w - 1)

        if not q:
            return False

        # Precompute flat neighbor-similarity barrier mask for blazing-fast BFS
        # Stop at dark ink OR sharp color jump (subject edges, gloves, shoes, ledges)
        barrier = is_ink | (grad > 30)

        # Also check that flood-filled pixels stay roughly near the top-edge color family
        # (smooth hue/chroma gradient — prevents leaking into a flat white glove or wall)
        top_sample = rgb[0, ::max(1, w // 32), :]
        med_rgb = np.median(top_sample, axis=0)
        # Compute border color spread so gradients (like cyan->blue sky) are allowed naturally
        spread = float(np.max(np.abs(top_sample - med_rgb).sum(axis=1))) + 110.0

        while q:
            y, x = q.popleft()
            bg[y, x] = True
            cr, cg, cb = int(r[y, x]), int(g[y, x]), int(b[y, x])
            for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx]:
                    if barrier[ny, nx]:
                        continue
                    nr, ng, nb = int(r[ny, nx]), int(g[ny, nx]), int(b[ny, nx])
                    # Local smoothness step stops at subtle subject boundaries
                    if abs(nr - cr) + abs(ng - cg) + abs(nb - cb) > 22:
                        continue
                    # Stay within a sane envelope around the backdrop gradient family
                    if abs(nr - med_rgb[0]) + abs(ng - med_rgb[1]) + abs(nb - med_rgb[2]) > max(240.0, spread * 1.9):
                        continue
                    visited[ny, nx] = True
                    q.append((ny, nx))

        # 3) Sanity check: backdrop must be meaningful (14%..84%) and cut must sit on real edges
        bg_frac = float(bg.mean())
        if bg_frac < 0.14 or bg_frac > 0.84:
            return False

        up = np.pad(bg[1:, :], ((0, 1), (0, 0)), constant_values=False)
        dn = np.pad(bg[:-1, :], ((1, 0), (0, 0)), constant_values=False)
        lt = np.pad(bg[:, 1:], ((0, 0), (0, 1)), constant_values=False)
        rt = np.pad(bg[:, :-1], ((0, 0), (1, 0)), constant_values=False)
        edge = (~bg) & (up | dn | lt | rt)
        edge_pixels = int(edge.sum())
        if edge_pixels == 0:
            return False
        hard_edge_ratio = float((barrier & edge).sum()) / edge_pixels
        if hard_edge_ratio < 0.55:
            # Cut wandered across smooth pixels instead of crisp ink/contrast outlines -> use BiRefNet!
            return False

        # 3b) Remove isolated dithering/compression speckles trapped inside the sky
        #     (any non-ink pixel whose surrounding 5x5 neighborhood is mostly bg — works
        #     cleanly on quantized 256-color PNGs and JPEG gradients without eating ink!).
        bg_i = bg.astype(np.int16)
        for _ in range(3):
            # Sum of 4-neighbors in bg; also check 2px out for tiny 2-3px dither dots
            nb = (
                np.pad(bg_i[1:, :], ((0, 1), (0, 0)))
                + np.pad(bg_i[:-1, :], ((1, 0), (0, 0)))
                + np.pad(bg_i[:, 1:], ((0, 0), (0, 1)))
                + np.pad(bg_i[:, :-1], ((0, 0), (1, 0)))
                + np.pad(bg_i[2:, :], ((0, 2), (0, 0)))
                + np.pad(bg_i[:-2, :], ((2, 0), (0, 0)))
                + np.pad(bg_i[:, 2:], ((0, 0), (0, 2)))
                + np.pad(bg_i[:, :-2], ((0, 0), (2, 0)))
            )
            specks = (~bg) & (~is_ink) & (nb >= 5)
            if not np.any(specks):
                break
            bg[specks] = True
            bg_i[specks] = 1

        # 4) Expand 1px onto anti-aliased backdrop fringe touching the ink border
        out_a = np.where(bg, 0, 255).astype(np.uint8)
        fringe = edge & (~is_ink) & (grad <= 60)
        # Only drop fringe if its color is much closer to adjacent bg than black ink
        out_a[fringe & (max_c >= 110)] = 0

        # Subtle outer anti-alias softening ONLY on mixed ink border pixels
        up2 = np.pad(out_a[1:, :] == 0, ((0, 1), (0, 0)), constant_values=False)
        dn2 = np.pad(out_a[:-1, :] == 0, ((1, 0), (0, 0)), constant_values=False)
        lt2 = np.pad(out_a[:, 1:] == 0, ((0, 0), (0, 1)), constant_values=False)
        rt2 = np.pad(out_a[:, :-1] == 0, ((0, 0), (1, 0)), constant_values=False)
        ink_edge = (out_a == 255) & (up2 | dn2 | lt2 | rt2) & (max_c >= 45) & (max_c < 140)
        out_a[ink_edge] = np.clip(255 - (max_c[ink_edge] - 30) * 1.4, 140, 255).astype(np.uint8)

        arr[:, :, 3] = out_a
        Image.fromarray(arr, "RGBA").save(out_path, format="PNG", optimize=True)
        return True
    except Exception:
        return False


def sharpen_cutout(path: str, max_w: int, max_h: int) -> None:
    """Cap dimensions & gently tighten hazy alpha halos on neural model outputs."""
    if not HAS_PIL:
        return
    try:
        with Image.open(path) as im:
            im = resize_rgba_cap(im.convert("RGBA"), max_w, max_h)
            r, g, b, a = im.split()
            lut = []
            for v in range(256):
                if v <= 28:
                    lut.append(0)
                elif v >= 228:
                    lut.append(255)
                else:
                    lut.append(int(round((v - 28) * 255 / (228 - 28))))
            a = a.point(lut)
            Image.merge("RGBA", (r, g, b, a)).save(path, format="PNG", optimize=True)
    except Exception:
        pass


def find_rembg_python():
    """Return a python executable that has `rembg` installed (fast find_spec check —
    avoids 15s+ numba/onnxruntime double-import timeouts!)."""
    candidates = [
        os.path.expanduser("~/.local/share/dotz-venv/bin/python"),
        os.path.expanduser("~/.local/share/dotz/depth-venv/bin/python"),
        sys.executable,
        shutil.which("python3") or "",
        shutil.which("python") or "",
    ]
    seen = set()
    for py in candidates:
        if not py or py in seen or not os.path.isfile(py):
            continue
        seen.add(py)
        try:
            r = subprocess.run(
                [py, "-c", "import importlib.util, sys; sys.exit(0 if importlib.util.find_spec('rembg') else 1)"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=5,
            )
            if r.returncode == 0:
                return py
        except Exception:
            continue
    return None


def file_digest(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()[:20]


ALLOWED_MODELS = {
    "auto",
    "flood",
    "birefnet-general-lite",
    "birefnet-general",
    "bria-rmbg",
    "isnet-anime",
    "u2netp",
}
CACHE_MAX_FILES = 40
CACHE_MAX_BYTES = 256 * 1024 * 1024


def prune_depth_cache(cache_dir: str) -> None:
    """Keep ~/.cache/dotz/depth bounded by count and total size (oldest mtime first)."""
    try:
        entries = []
        total = 0
        for name in os.listdir(cache_dir):
            if not name.endswith(".png"):
                continue
            p = os.path.join(cache_dir, name)
            try:
                st = os.stat(p)
            except OSError:
                continue
            entries.append((st.st_mtime, st.st_size, p))
            total += st.st_size
        entries.sort()
        while entries and (len(entries) > CACHE_MAX_FILES or total > CACHE_MAX_BYTES):
            _, sz, p = entries.pop(0)
            try:
                os.remove(p)
                total -= sz
            except OSError:
                pass
            rect_p = p + ".rect.json"
            if os.path.isfile(rect_p):
                try:
                    os.remove(rect_p)
                except OSError:
                    pass
    except Exception:
        pass


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("wallpaper", help="Path to background wallpaper image")
    ap.add_argument(
        "--model",
        default="auto",
        help="auto (smart edge flood-fill or birefnet-general-lite), flood, birefnet-general-lite, birefnet-general, bria-rmbg, isnet-anime, u2netp",
    )
    ap.add_argument("--max-w", type=int, default=1920)
    ap.add_argument("--max-h", type=int, default=1080)
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--ignore-sidecar", action="store_true")
    args = ap.parse_args()

    bg = os.path.expanduser(args.wallpaper.strip())
    if not os.path.isfile(bg):
        emit({"ok": False, "error": "missing_wallpaper", "hint": f"File not found: {bg}"})
        return 1

    # 1) Manual sidecar cutout (<name>.fg.png) wins unless skipped
    if not args.force and not args.ignore_sidecar:
        sidecar = find_sidecar(bg)
        if sidecar:
            emit({"ok": True, "fgPath": sidecar, "source": "sidecar"})
            return 0

    cache_dir = os.path.join(
        os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
        "dotz",
        "depth",
    )
    os.makedirs(cache_dir, exist_ok=True)
    req_model = args.model.strip().lower()
    if req_model not in ALLOWED_MODELS:
        emit({"ok": False, "error": "invalid_model", "hint": f"Unsupported model: {req_model}"})
        return 1
    max_w = max(64, int(args.max_w))
    max_h = max(64, int(args.max_h))
    out_path = os.path.join(cache_dir, f"{file_digest(bg)}-{req_model}-{max_w}x{max_h}.png")

    # 2) Cache hit — instant, zero CPU!
    if not args.force and os.path.isfile(out_path) and os.path.getsize(out_path) > 0:
        emit({"ok": True, "fgPath": out_path, "source": "cache"})
        return 0

    # 3) Smart native-res edge flood-fill (C11 `dotz-mask` first, Python fallback!)
    if req_model in ("auto", "flood"):
        tmp_edge = out_path + ".edge.tmp"
        c_bin = os.path.join(os.path.dirname(os.path.abspath(__file__)), "depth-mask", "dotz-mask")
        edge_ok = False
        if os.path.isfile(c_bin) and os.access(c_bin, os.X_OK):
            try:
                rc = subprocess.run(
                    [c_bin, bg, tmp_edge, str(max_w), str(max_h)],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=15,
                ).returncode
                edge_ok = (rc == 0 and os.path.isfile(tmp_edge) and os.path.getsize(tmp_edge) > 0)
            except Exception:
                edge_ok = False
        else:
            edge_ok = try_auto_edge_cutout(bg, tmp_edge, max_w, max_h)
        if edge_ok:
            os.replace(tmp_edge, out_path)
            tmp_rect = tmp_edge + ".rect.json"
            out_rect = out_path + ".rect.json"
            if os.path.isfile(tmp_rect):
                os.replace(tmp_rect, out_rect)
            elif os.path.isfile(out_rect):
                try:
                    os.remove(out_rect)
                except OSError:
                    pass
            prune_depth_cache(cache_dir)
            emit({"ok": True, "fgPath": out_path, "source": "auto-edge"})
            return 0
        if os.path.exists(tmp_edge):
            os.remove(tmp_edge)
        if os.path.exists(tmp_edge + ".rect.json"):
            try:
                os.remove(tmp_edge + ".rect.json")
            except OSError:
                pass
        if req_model == "flood":
            emit({"ok": False, "error": "flood_failed", "hint": "Image does not have a smooth outline-bounded backdrop; try --model birefnet-general-lite"})
            return 2

    # 4) Best laptop-friendly neural matting model (photos, hair, complex scenes)
    nn_model = "birefnet-general-lite" if req_model == "auto" else args.model.strip()
    py = find_rembg_python()
    if not py:
        emit({"ok": False, "error": "rembg_missing", "hint": INSTALL_HINT})
        return 2

    tmp_path = out_path + ".tmp"
    runner = (
        "import sys\n"
        "from rembg import new_session, remove\n"
        "src, dst, model = sys.argv[1], sys.argv[2], sys.argv[3]\n"
        "session = new_session(model)\n"
        "with open(src, 'rb') as fi:\n"
        "    out = remove(fi.read(), session=session)\n"
        "with open(dst, 'wb') as fo:\n"
        "    fo.write(out)\n"
    )
    try:
        proc = subprocess.run([py, "-c", runner, bg, tmp_path, nn_model], capture_output=True, text=True)
        if proc.returncode != 0 or not os.path.isfile(tmp_path) or os.path.getsize(tmp_path) == 0:
            if os.path.exists(tmp_path):
                os.remove(tmp_path)
            err = (proc.stderr or "rembg failed").strip().splitlines()[-1]
            emit({"ok": False, "error": "rembg_failed", "hint": err})
            return 3
        sharpen_cutout(tmp_path, max_w, max_h)
        os.replace(tmp_path, out_path)
        stale_rect = out_path + ".rect.json"
        if os.path.isfile(stale_rect):
            try:
                os.remove(stale_rect)
            except OSError:
                pass
        prune_depth_cache(cache_dir)
        emit({"ok": True, "fgPath": out_path, "source": "rembg", "model": nn_model})
        return 0
    except Exception as e:
        if os.path.exists(tmp_path):
            os.remove(tmp_path)
        emit({"ok": False, "error": "exception", "hint": str(e)})
        return 4


if __name__ == "__main__":
    sys.exit(main())
