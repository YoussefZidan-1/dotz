#!/usr/bin/env python3
"""Fetch the sharpest icon/preview for ANY copied URL and save a crisp square PNG (<= 128x128).
Never gives up on 403/429/Cloudflare/timeout/JS-only pages: always falls back through
site apple-touch-icon -> og:image -> largest icon -> /favicon.ico -> Google s2/favicons
-> DuckDuckGo ip3 -> Icon Horse -> apex domain!"""
import hashlib
import html
import io
import ipaddress
import os
import re
import socket
import ssl
import sys
import time
import urllib.parse
import urllib.request

try:
    from PIL import Image
    HAS_PIL = True
except Exception:
    HAS_PIL = False

MAX_HTML = 512 * 1024      # 512 KB (many modern sites exceed 256 KB!)
MAX_IMG = 5 * 1024 * 1024  # 5 MB
TARGET_SIZE = 128
TIMEOUT = 4.0
UA = "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0"

# Lenient SSL context for occasional misconfigured/self-signed sites when fetching favicons
SSL_CTX = ssl.create_default_context()


def normalize_url(raw: str) -> str:
    u = str(raw or "").strip().rstrip(").,;\"'")
    if u.lower().startswith("www."):
        u = "https://" + u
    return u


CACHE_MAX_FILES = 400
CACHE_MAX_BYTES = 50 * 1024 * 1024
CACHE_MAX_AGE_SEC = 30 * 24 * 3600
SENSITIVE_QUERY_RE = re.compile(
    r"(?:^|&)(?:token|access_token|auth|api_key|apikey|key|secret|password|passwd|session|sid|sig|signature|code|jwt|bearer|reset|verify|nonce)=",
    re.IGNORECASE,
)


def is_public_ip(ip_str: str) -> bool:
    try:
        ip = ipaddress.ip_address(ip_str)
    except ValueError:
        return False
    return ip.is_global and not (
        ip.is_private
        or ip.is_loopback
        or ip.is_link_local
        or ip.is_multicast
        or ip.is_reserved
        or ip.is_unspecified
    )


def safe_url(u: str) -> bool:
    try:
        p = urllib.parse.urlparse(u)
        if p.scheme not in ("http", "https") or not p.netloc:
            return False
        host = (p.hostname or "").strip().lower()
        if not host or host in ("localhost",) or host.endswith((".local", ".internal", ".lan")):
            return False
        # Block literal private/loopback IPs without DNS lookup.
        try:
            ipaddress.ip_address(host)
            if not is_public_ip(host):
                return False
        except ValueError:
            pass
        # Resolve DNS and verify every returned IP is globally routable (SSRF guard).
        infos = socket.getaddrinfo(host, p.port or (443 if p.scheme == "https" else 80), type=socket.SOCK_STREAM)
        if not infos:
            return False
        for info in infos:
            if not is_public_ip(info[4][0]):
                return False
        return True
    except Exception:
        return False


def has_sensitive_query(u: str) -> bool:
    try:
        q = urllib.parse.urlparse(u).query
        return bool(q and SENSITIVE_QUERY_RE.search(q))
    except Exception:
        return False


class _SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not safe_url(newurl):
            raise urllib.error.URLError("blocked non-public redirect target")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


_OPENER = urllib.request.build_opener(
    urllib.request.HTTPSHandler(context=SSL_CTX),
    _SafeRedirectHandler(),
)


def prune_cache(cache_dir: str) -> None:
    try:
        now = time.time()
        entries = []
        total = 0
        for name in os.listdir(cache_dir):
            p = os.path.join(cache_dir, name)
            if not os.path.isfile(p):
                continue
            try:
                st = os.stat(p)
            except OSError:
                continue
            if now - st.st_mtime > CACHE_MAX_AGE_SEC:
                try:
                    os.remove(p)
                    continue
                except OSError:
                    pass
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
    except Exception:
        pass


def save_crisp_png(img_data: bytes, out_path: str) -> bool:
    """Save a crisp square PNG: picks largest ICO frame, center-crops, LANCZOS-downscales."""
    if not img_data or len(img_data) < 32:
        return False
    if HAS_PIL:
        try:
            with Image.open(io.BytesIO(img_data)) as im:
                if getattr(im, "format", "") == "ICO" and hasattr(im, "info"):
                    sizes = im.info.get("sizes")
                    if sizes:
                        best = max(sizes, key=lambda s: s[0] * s[1])
                        try:
                            im.size = best
                        except Exception:
                            pass
                if im.mode not in ("RGBA", "RGB"):
                    im = im.convert("RGBA" if "A" in im.mode or im.mode == "P" else "RGB")
                w, h = im.size
                if w <= 0 or h <= 0:
                    return False
                side = min(w, h)
                if w != h:
                    left = (w - side) // 2
                    top = (h - side) // 2
                    im = im.crop((left, top, left + side, top + side))
                if side > TARGET_SIZE:
                    im = im.resize((TARGET_SIZE, TARGET_SIZE), Image.Resampling.LANCZOS)
                im.save(out_path, format="PNG", optimize=True)
            return True
        except Exception:
            return False
    # Without PIL, reject HTML/JSON responses that slipped through
    head = img_data[:32].lstrip().lower()
    if head.startswith((b"<!doc", b"<html", b"<svg", b"{")):
        return False
    try:
        with open(out_path, "wb") as f:
            f.write(img_data)
        return True
    except Exception:
        return False


def download_head_checked(url: str):
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": UA,
            "Accept": "text/html,image/*,*/*;q=0.8",
            "Accept-Language": "en-US,en;q=0.8",
        },
    )
    with _OPENER.open(req, timeout=TIMEOUT) as resp:
        ctype = (resp.headers.get("Content-Type") or "").lower()
        limit = MAX_IMG if ctype.startswith("image/") else MAX_HTML
        data = resp.read(limit)
        return data, ctype


def download_image(url: str):
    req = urllib.request.Request(
        url,
        headers={"User-Agent": UA, "Accept": "image/avif,image/webp,image/png,image/*,*/*;q=0.8"},
    )
    with _OPENER.open(req, timeout=TIMEOUT) as resp:
        ctype = (resp.headers.get("Content-Type") or "").lower()
        if ctype and ("html" in ctype or "svg" in ctype or "json" in ctype):
            return None
        data = resp.read(MAX_IMG + 1)
        if len(data) > MAX_IMG or len(data) < 32:
            return None
        return data


def _parse_icon_size(tag: str) -> int:
    m = re.search(r'sizes=["\']([^"\']+)["\']', tag, re.IGNORECASE)
    if not m:
        return 0
    val = m.group(1).lower()
    if "any" in val:
        return 256
    best = 0
    for sm in re.finditer(r"(\d+)\s*x\s*(\d+)", val):
        best = max(best, int(sm.group(1)) * int(sm.group(2)))
    return best


def apex_domain(host: str) -> str:
    parts = host.lower().split(".")
    if len(parts) <= 2:
        return host
    return ".".join(parts[-2:])


def extract_fallback_candidates(base_url: str):
    """Always-available domain favicon fallbacks (work even when HTML is blocked by 403/JS!)."""
    parsed = urllib.parse.urlparse(base_url)
    host = parsed.netloc.split("@")[-1].split(":")[0]
    if not host:
        return []
    hosts = [host]
    apex = apex_domain(host)
    if apex and apex != host:
        hosts.append(apex)

    out = []
    seen = set()

    def add(u):
        if u and u not in seen and safe_url(u):
            seen.add(u)
            out.append(u)

    for h in hosts:
        q = urllib.parse.quote(h)
        add(f"https://www.google.com/s2/favicons?sz=128&domain={q}")
        add(f"https://icons.duckduckgo.com/ip3/{q}.ico")
        add(f"https://icon.horse/icon/{q}")
        add(f"https://{h}/favicon.ico")
        add(f"{parsed.scheme}://{h}/favicon.ico")
    return out


def extract_html_candidates(page_html: str, base_url: str):
    """Extract apple-touch-icon, og:image, twitter:image, and largest non-SVG icon."""
    candidates = []
    seen = set()

    def add(raw: str):
        if not raw:
            return
        resolved = urllib.parse.urljoin(base_url, html.unescape(raw.strip()))
        if safe_url(resolved) and resolved not in seen:
            seen.add(resolved)
            candidates.append(resolved)

    touch_icons = []
    for m in re.finditer(r'<link\b[^>]+rel=["\'][^"\']*apple-touch-icon[^"\']*["\'][^>]*>', page_html, re.IGNORECASE):
        tag = m.group(0)
        hm = re.search(r'href=["\']([^"\']+)["\']', tag, re.IGNORECASE)
        if hm:
            touch_icons.append((_parse_icon_size(tag), hm.group(1)))
    for _, href in sorted(touch_icons, key=lambda x: x[0], reverse=True):
        add(href)

    meta_patterns = [
        r'<meta[^>]+property=["\']og:image(?::secure_url)?["\'][^>]+content=["\']([^"\']+)["\']',
        r'<meta[^>]+content=["\']([^"\']+)["\'][^>]+property=["\']og:image(?::secure_url)?["\']',
        r'<meta[^>]+name=["\']twitter:image(?::src)?["\'][^>]+content=["\']([^"\']+)["\']',
        r'<meta[^>]+content=["\']([^"\']+)["\'][^>]+name=["\']twitter:image(?::src)?["\']',
    ]
    for pat in meta_patterns:
        for m in re.finditer(pat, page_html, re.IGNORECASE):
            add(m.group(1))

    icons = []
    for m in re.finditer(r'<link\b[^>]+rel=["\'](?:shortcut\s+)?icon["\'][^>]*>', page_html, re.IGNORECASE):
        tag = m.group(0)
        hm = re.search(r'href=["\']([^"\']+)["\']', tag, re.IGNORECASE)
        if hm:
            href = hm.group(1)
            if not href.lower().split("?")[0].endswith(".svg"):
                icons.append((_parse_icon_size(tag), href))
    for _, href in sorted(icons, key=lambda x: x[0], reverse=True):
        add(href)

    return candidates


def image_area(img_data: bytes) -> int:
    if not HAS_PIL:
        return len(img_data)
    try:
        with Image.open(io.BytesIO(img_data)) as im:
            w, h = im.size
            return w * h
    except Exception:
        return 0


def main():
    if os.environ.get("DOTZ_LINK_PREVIEW_DISABLE") == "1":
        return
    if len(sys.argv) < 2:
        return
    url = normalize_url(sys.argv[1])
    if has_sensitive_query(url) or not safe_url(url):
        return

    cache_dir = os.path.join(
        os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
        "dotz",
        "link-previews",
    )
    os.makedirs(cache_dir, exist_ok=True)
    digest = hashlib.sha256(url.encode("utf-8")).hexdigest()[:24]
    out_path = os.path.join(cache_dir, digest + "-v3.png")
    if os.path.isfile(out_path) and os.path.getsize(out_path) > 32:
        print(out_path)
        return

    candidates = []
    # Step 1: Try fetching the page directly — NEVER abort on 403/429/timeout/oversize!
    try:
        data, ctype = download_head_checked(url)
        if data:
            if ctype.startswith("image/") and save_crisp_png(data, out_path):
                print(out_path)
                return
            if "html" in ctype or b"<head" in data[:4096].lower():
                page_html = data.decode("utf-8", errors="ignore")
                candidates.extend(extract_html_candidates(page_html, url)[:6])
    except Exception:
        pass

    # Step 2: ALWAYS append resilient domain favicon APIs so blocked sites still get crisp icons!
    seen = set(candidates)
    for fb in extract_fallback_candidates(url):
        if fb not in seen:
            seen.add(fb)
            candidates.append(fb)

    best_data = None
    best_area = 0
    for cand in candidates[:10]:
        try:
            img_data = download_image(cand)
            if not img_data:
                continue
            area = image_area(img_data)
            if area <= 0:
                continue
            if area > best_area:
                best_area = area
                best_data = img_data
            # Stop immediately once we have a crisp >= 64x64 icon/image
            if area >= 64 * 64:
                break
        except Exception:
            continue

    if best_data and save_crisp_png(best_data, out_path):
        prune_cache(cache_dir)
        print(out_path)


if __name__ == "__main__":
    main()
