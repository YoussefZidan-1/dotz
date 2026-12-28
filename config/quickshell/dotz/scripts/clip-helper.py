#!/usr/bin/env python3
"""Clipboard image, thumbnail, OCR, QR code, and cleanup helper for dotz.

Subcommands:
  save-image <mime>   Read raw image bytes from stdin, save lossless PNG + crisp thumbnail.
  ocr <image_path>    Extract text from an image using local `tesseract` (offline).
  qr <out_path>       Read text from stdin and render a crisp QR code PNG via `qrencode`.
  prune               Read JSON array of active filenames on stdin and delete stale images/thumbs.
"""
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile

try:
    from PIL import Image
    Image.MAX_IMAGE_PIXELS = 40_000_000
    HAS_PIL = True
except Exception:
    HAS_PIL = False

MAX_IMAGE_BYTES = 25 * 1024 * 1024  # 25 MB safety cap
THUMB_MAX_W = 480
THUMB_MAX_H = 360

DATA_DIR = os.path.join(
    os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"),
    "dotz",
    "clipboard-images",
)
THUMB_DIR = os.path.join(
    os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
    "dotz",
    "clipboard-thumbs",
)


def atomic_write_bytes(path: str, data: bytes) -> None:
    parent = os.path.dirname(path) or "."
    os.makedirs(parent, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".dotz-clip-", dir=parent)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as f:
            fd = -1
            f.write(data)
        os.replace(tmp, path)
    except Exception:
        if fd >= 0:
            try:
                os.close(fd)
            except OSError:
                pass
        if os.path.exists(tmp):
            try:
                os.remove(tmp)
            except OSError:
                pass
        raise


def dominant_hex(im) -> str:
    try:
        small = im.convert("RGB").resize((24, 24), Image.Resampling.BILINEAR)
        # Quantize slightly to find most representative non-extreme color
        pal = small.quantize(colors=6)
        palette = pal.getpalette() or []
        counts = sorted(pal.getcolors() or [], reverse=True)
        for _, idx in counts:
            if idx * 3 + 2 < len(palette):
                r, g, b = palette[idx * 3:idx * 3 + 3]
                return f"#{r:02X}{g:02X}{b:02X}"
    except Exception:
        pass
    return ""


import re


def is_safe_svg(data: bytes) -> bool:
    if not data or len(data) < 20 or len(data) > 2 * 1024 * 1024:
        return False
    try:
        text = data.decode("utf-8", errors="strict")
    except UnicodeDecodeError:
        return False
    stripped = text.lstrip("\ufeff \t\r\n").lower()
    if not (stripped.startswith("<svg") or ("<?xml" in stripped[:80] and "<svg" in stripped[:1024])):
        return False
    low = text.lower()
    if "<!entity" in low or ("<!doctype" in low and "system" in low):
        return False
    if re.search(r'(?:xlink:)?href\s*=\s*["\']\s*(?:https?:|file:|ftp:|//)', low):
        return False
    if re.search(r'url\(\s*["\']?\s*(?:https?:|file:|ftp:|//)', low):
        return False
    return True


def cmd_save_image(mime: str) -> None:
    raw = sys.stdin.buffer.read(MAX_IMAGE_BYTES + 1)
    if not raw or len(raw) < 16:
        print(json.dumps({"ok": False, "error": "empty"}))
        return
    if len(raw) > MAX_IMAGE_BYTES:
        print(json.dumps({"ok": False, "error": "too_large"}))
        return

    os.makedirs(DATA_DIR, mode=0o700, exist_ok=True)
    os.makedirs(THUMB_DIR, mode=0o700, exist_ok=True)

    # Support SVG payloads cleanly if rsvg-convert is installed
    low_mime = (mime or "").lower()
    head = raw[:64].lstrip().lower()
    if "svg" in low_mime or head.startswith((b"<svg", b"<?xml")):
        rsvg = shutil.which("rsvg-convert")
        if rsvg and is_safe_svg(raw):
            try:
                res = subprocess.run(
                    [rsvg, "-f", "png"],
                    input=raw,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    timeout=5.0,
                    check=False,
                )
                if res.returncode == 0 and len(res.stdout) > 32:
                    raw = res.stdout
            except Exception:
                pass

    digest = hashlib.sha256(raw).hexdigest()[:20]
    img_path = os.path.join(DATA_DIR, f"img-{digest}.png")
    thumb_path = os.path.join(THUMB_DIR, f"thumb-{digest}.png")

    width = 0
    height = 0
    fmt = "PNG"
    has_alpha = False
    dom_color = ""
    out_bytes = raw

    if HAS_PIL:
        try:
            with Image.open(io.BytesIO(raw)) as im:
                fmt = (im.format or "PNG").upper()
                # Convert animated/palette/other formats cleanly to PNG for consistent wl-copy & QML display
                has_alpha = ("A" in im.mode) or (im.mode == "P" and "transparency" in im.info)
                rgba = im.convert("RGBA" if has_alpha else "RGB")
                width, height = rgba.size
                if width <= 0 or height <= 0:
                    print(json.dumps({"ok": False, "error": "invalid_dims"}))
                    return
                dom_color = dominant_hex(rgba)

                # Save full lossless PNG only if not already cached
                if not os.path.isfile(img_path):
                    full_buf = io.BytesIO()
                    rgba.save(full_buf, format="PNG")
                    out_bytes = full_buf.getvalue()
                    atomic_write_bytes(img_path, out_bytes)
                else:
                    out_bytes = b""

                # Save crisp thumbnail (aspect preserved!)
                if not os.path.isfile(thumb_path):
                    thumb = rgba.copy()
                    thumb.thumbnail((THUMB_MAX_W, THUMB_MAX_H), Image.Resampling.LANCZOS)
                    tbuf = io.BytesIO()
                    thumb.save(tbuf, format="PNG", optimize=True)
                    atomic_write_bytes(thumb_path, tbuf.getvalue())
        except Exception as e:
            print(json.dumps({"ok": False, "error": "decode_failed", "detail": str(e)[:120]}))
            return
    else:
        if not os.path.isfile(img_path):
            atomic_write_bytes(img_path, raw)
        thumb_path = img_path

    file_size = os.path.getsize(img_path) if os.path.isfile(img_path) else len(out_bytes)
    print(json.dumps({
        "ok": True,
        "hash": digest,
        "imagePath": img_path,
        "thumbPath": thumb_path,
        "width": width,
        "height": height,
        "bytes": file_size,
        "format": fmt,
        "hasAlpha": has_alpha,
        "dominantColor": dom_color,
    }))


def cmd_ocr(image_path: str) -> None:
    tess = shutil.which("tesseract")
    if not tess:
        print(json.dumps({"ok": False, "error": "tesseract_missing", "hint": "Install tesseract + tesseract-data-eng"}))
        return
    if not image_path or not os.path.isfile(image_path):
        print(json.dumps({"ok": False, "error": "file_missing"}))
        return
    try:
        res = subprocess.run(
            [tess, image_path, "stdout", "--psm", "3"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=15.0,
            check=False,
        )
        text = res.stdout.decode("utf-8", errors="ignore").strip()
        if res.returncode != 0:
            print(json.dumps({"ok": False, "error": "ocr_failed"}))
            return
        print(json.dumps({"ok": True, "text": text}, ensure_ascii=False))
    except subprocess.TimeoutExpired:
        print(json.dumps({"ok": False, "error": "ocr_timeout"}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": "ocr_error", "detail": str(e)[:120]}))


def cmd_qr(out_path: str) -> None:
    qrenc = shutil.which("qrencode")
    if not qrenc:
        print(json.dumps({"ok": False, "error": "qrencode_missing"}))
        return
    text = sys.stdin.read(4096)
    if not text.strip():
        print(json.dumps({"ok": False, "error": "empty"}))
        return
    parent = os.path.dirname(out_path) or "/tmp"
    os.makedirs(parent, mode=0o700, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".dotz-qr-", suffix=".png", dir=parent)
    os.close(fd)
    try:
        os.chmod(tmp, 0o600)
        res = subprocess.run(
            [qrenc, "-s", "8", "-m", "2", "-t", "PNG", "-o", tmp],
            input=text.encode("utf-8"),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=5.0,
            check=False,
        )
        if res.returncode != 0 or not os.path.isfile(tmp):
            if os.path.exists(tmp):
                os.remove(tmp)
            print(json.dumps({"ok": False, "error": "qr_failed"}))
            return
        os.replace(tmp, out_path)
        print(json.dumps({"ok": True, "path": out_path}))
    except Exception as e:
        if os.path.exists(tmp):
            try:
                os.remove(tmp)
            except OSError:
                pass
        print(json.dumps({"ok": False, "error": str(e)[:120]}))


def cmd_prune() -> None:
    try:
        keep_list = json.loads(sys.stdin.read() or "[]")
        keep = set(os.path.basename(str(p)) for p in keep_list if p)
    except Exception:
        print(json.dumps({"ok": False, "error": "bad_input"}))
        return

    removed = 0
    for d in (DATA_DIR, THUMB_DIR):
        if not os.path.isdir(d):
            continue
        for name in os.listdir(d):
            if not (name.startswith("img-") or name.startswith("thumb-")):
                continue
            if name in keep:
                continue
            p = os.path.join(d, name)
            try:
                if os.path.isfile(p):
                    os.remove(p)
                    removed += 1
            except OSError:
                pass
    print(json.dumps({"ok": True, "removed": removed}))


def main():
    if len(sys.argv) < 2:
        print(json.dumps({"ok": False, "error": "usage"}))
        return
    cmd = sys.argv[1]
    if cmd == "save-image":
        cmd_save_image(sys.argv[2] if len(sys.argv) >= 3 else "image/png")
    elif cmd == "ocr":
        cmd_ocr(sys.argv[2] if len(sys.argv) >= 3 else "")
    elif cmd == "qr":
        cmd_qr(sys.argv[2] if len(sys.argv) >= 3 else "")
    elif cmd == "prune":
        cmd_prune()
    else:
        print(json.dumps({"ok": False, "error": "unknown_cmd"}))


if __name__ == "__main__":
    main()
