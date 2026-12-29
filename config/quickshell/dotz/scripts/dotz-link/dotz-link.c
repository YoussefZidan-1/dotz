/*
 * dotz-link: Native C11 website favicon & rich link metadata fetcher.
 *
 * Replaces fetch-link-preview.py in the hot path (~3-5 MB RSS vs ~45 MB Python/Pillow).
 * Uses ONLY lightweight native libs: libcurl, libpng, libjpeg, libwebp, libsodium, -lm
 * (zero GTK/Cairo/Pango/GLib bloat; optional SVG icons rasterized via rsvg-convert pipe).
 *
 * Design invariants:
 *   1. Strict FAVICON vs PREVIEW separation: wide social banners (og:image) are NEVER
 *      used as square row icons!
 *   2. Manual SSRF-checked redirects on every hop (public IPs only, no localhost/LAN/metadata).
 *   3. Sensitive query params (?token=, ?key=, ?secret=, etc.) skip network entirely.
 *   4. Domain-level icon caching (dom-<hash>-icon-v4.png) + URL-level meta/og cache.
 *   5. Built-in multi-size ICO parser picks the largest embedded PNG/BMP frame.
 *   6. Dark-transparent icon detection so UI badges place dark logos on light backing.
 *   7. Atomic 0600 writes + bounded cache pruning.
 *
 * Usage:
 *   dotz-link <url>           # prints icon PNG path (legacy)
 *   dotz-link --json <url>    # prints {ok,icon,preview,title,site,darkIcon,hasAlpha}
 */
#include <arpa/inet.h>
#include <ctype.h>
#include <curl/curl.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <jpeglib.h>
#include <math.h>
#include <netdb.h>
#include <png.h>
#include <poll.h>
#include <setjmp.h>
#include <sodium.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <webp/decode.h>

#define MAX_HTML_BYTES     (512UL * 1024UL)
#define MAX_MANIFEST_BYTES (128UL * 1024UL)
#define MAX_SVG_BYTES      (256UL * 1024UL)
#define MAX_IMG_BYTES      (5UL * 1024UL * 1024UL)
#define MAX_REDIRECTS      6
#define MAX_CANDIDATES     18
#define MAX_URL_LEN        1024
#define ICON_TARGET        128
#define PREVIEW_MAX_W      520
#define PREVIEW_MAX_H      300
#define NEG_CACHE_TTL      (6 * 3600)
#define CACHE_MAX_AGE_SEC  (30 * 24 * 3600)
#define CACHE_MAX_FILES    500
#define CACHE_MAX_BYTES    (60UL * 1024UL * 1024UL)
#define MAX_PIXELS         (16UL * 1000UL * 1000UL)

static const char *USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64; rv:132.0) Gecko/20100101 Firefox/132.0";

typedef struct {
    int w, h;
    bool has_alpha;
    unsigned char *rgba;
} Image;

static void img_free(Image *im) {
    if (im && im->rgba) free(im->rgba);
    if (im) { im->rgba = NULL; im->w = 0; im->h = 0; im->has_alpha = false; }
}

typedef struct {
    unsigned char *data;
    size_t len;
    size_t cap;
    size_t limit;
    bool truncated;
    char ctype[128];
} Buffer;

static void json_print_escaped(const char *s) {
    if (!s) { fputs("\"\"", stdout); return; }
    putchar('"');
    for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
        switch (*p) {
            case '"':  fputs("\\\"", stdout); break;
            case '\\': fputs("\\\\", stdout); break;
            case '\b': fputs("\\b", stdout);  break;
            case '\f': fputs("\\f", stdout);  break;
            case '\n': fputs("\\n", stdout);  break;
            case '\r': fputs("\\r", stdout);  break;
            case '\t': fputs("\\t", stdout);  break;
            default:
                if (*p < 0x20) printf("\\u%04x", (unsigned)*p);
                else putchar((int)*p);
                break;
        }
    }
    putchar('"');
}

static bool mkdir_p_0700(const char *path) {
    char tmp[1024];
    int len = snprintf(tmp, sizeof(tmp), "%s", path);
    if (len <= 0 || (size_t)len >= sizeof(tmp)) return false;
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            if (mkdir(tmp, 0700) != 0 && errno != EEXIST) return false;
            *p = '/';
        }
    }
    return mkdir(tmp, 0700) == 0 || errno == EEXIST;
}

static bool atomic_write_bytes(const char *path, const unsigned char *data, size_t len) {
    char dir[1024], tmp[1100];
    int dn = snprintf(dir, sizeof(dir), "%s", path);
    if (dn <= 0 || (size_t)dn >= sizeof(dir)) return false;
    char *slash = strrchr(dir, '/');
    if (slash) *slash = '\0';
    else strcpy(dir, ".");
    int tn = snprintf(tmp, sizeof(tmp), "%s/.dotz-lp-XXXXXX", dir);
    if (tn <= 0 || (size_t)tn >= sizeof(tmp)) return false;

    int fd = mkstemp(tmp);
    if (fd < 0) return false;
    (void)fchmod(fd, 0600);
    size_t off = 0;
    while (off < len) {
        ssize_t w = write(fd, data + off, len - off);
        if (w <= 0) { close(fd); unlink(tmp); return false; }
        off += (size_t)w;
    }
    if (close(fd) != 0 || rename(tmp, path) != 0) { unlink(tmp); return false; }
    return true;
}

static unsigned char *slurp_file(const char *path, size_t max_bytes, size_t *out_len) {
    FILE *fp = fopen(path, "rb");
    if (!fp) return NULL;
    struct stat st;
    if (fstat(fileno(fp), &st) != 0 || st.st_size < 0 || (size_t)st.st_size > max_bytes) {
        fclose(fp);
        return NULL;
    }
    size_t sz = (size_t)st.st_size;
    unsigned char *buf = malloc(sz + 1);
    if (!buf) { fclose(fp); return NULL; }
    size_t got = sz > 0 ? fread(buf, 1, sz, fp) : 0;
    fclose(fp);
    if (got != sz) { free(buf); return NULL; }
    buf[sz] = '\0';
    *out_len = sz;
    return buf;
}

static void sha256_hex_prefix(const char *s, size_t bytes, char *out) {
    unsigned char hash[crypto_hash_sha256_BYTES];
    crypto_hash_sha256(hash, (const unsigned char *)s, strlen(s));
    for (size_t i = 0; i < bytes; i++) snprintf(out + i * 2, 3, "%02x", hash[i]);
    out[bytes * 2] = '\0';
}

/* ---- URL & SSRF helpers ---- */
static void normalize_url(const char *raw, char *out, size_t osz) {
    while (*raw && isspace((unsigned char)*raw)) raw++;
    size_t n = strlen(raw);
    while (n > 0 && (isspace((unsigned char)raw[n - 1]) || strchr(").,;\"'", raw[n - 1]))) n--;
    if (n >= 4 && strncasecmp(raw, "www.", 4) == 0) {
        int r = snprintf(out, osz, "https://%.*s", (int)n, raw);
        if (r < 0 || (size_t)r >= osz) out[0] = '\0';
    } else {
        int r = snprintf(out, osz, "%.*s", (int)n, raw);
        if (r < 0 || (size_t)r >= osz) out[0] = '\0';
    }
}

static bool parse_url_parts(const char *u, char *scheme, size_t ssz, char *host, size_t hsz, int *port) {
    const char *p = strstr(u, "://");
    if (!p) return false;
    size_t slen = (size_t)(p - u);
    if (slen == 0 || slen >= ssz) return false;
    for (size_t i = 0; i < slen; i++) scheme[i] = (char)tolower((unsigned char)u[i]);
    scheme[slen] = '\0';
    if (strcmp(scheme, "http") != 0 && strcmp(scheme, "https") != 0) return false;

    const char *hp = p + 3;
    const char *end = hp;
    while (*end && *end != '/' && *end != '?' && *end != '#') end++;
    const char *at = memchr(hp, '@', (size_t)(end - hp));
    if (at) hp = at + 1;

    *port = strcmp(scheme, "https") == 0 ? 443 : 80;
    const char *hend = end;
    if (*hp == '[') {
        hp++;
        const char *rb = memchr(hp, ']', (size_t)(end - hp));
        if (!rb) return false;
        hend = rb;
        if (rb + 1 < end && rb[1] == ':') *port = atoi(rb + 2);
    } else {
        const char *col = memchr(hp, ':', (size_t)(end - hp));
        if (col) {
            hend = col;
            *port = atoi(col + 1);
        }
    }
    size_t hlen = (size_t)(hend - hp);
    if (hlen == 0 || hlen >= hsz) return false;
    for (size_t i = 0; i < hlen; i++) host[i] = (char)tolower((unsigned char)hp[i]);
    host[hlen] = '\0';
    return true;
}

static bool is_public_ipv4(const struct in_addr *a) {
    uint32_t ip = ntohl(a->s_addr);
    if ((ip >> 24) == 0) return false;                         /* 0.0.0.0/8 */
    if ((ip >> 24) == 10) return false;                        /* 10.0.0.0/8 */
    if ((ip >> 22) == (100U << 2 | 1U)) return false;          /* 100.64.0.0/10 CGNAT */
    if ((ip >> 24) == 127) return false;                       /* 127.0.0.0/8 */
    if ((ip >> 16) == (169U << 8 | 254U)) return false;        /* 169.254.0.0/16 */
    if ((ip >> 20) == (172U << 4 | 1U)) return false;          /* 172.16.0.0/12 */
    if ((ip >> 16) == (192U << 8 | 168U)) return false;        /* 192.168.0.0/16 */
    if ((ip >> 24) >= 224) return false;                       /* multicast + reserved */
    return true;
}

static bool is_public_ipv6(const struct in6_addr *a) {
    const unsigned char *b = a->s6_addr;
    if (IN6_IS_ADDR_UNSPECIFIED(a) || IN6_IS_ADDR_LOOPBACK(a) ||
        IN6_IS_ADDR_LINKLOCAL(a) || IN6_IS_ADDR_MULTICAST(a)) return false;
    if ((b[0] & 0xFE) == 0xFC) return false;                   /* fc00::/7 ULA */
    if (IN6_IS_ADDR_V4MAPPED(a)) {
        struct in_addr v4;
        memcpy(&v4.s_addr, b + 12, 4);
        return is_public_ipv4(&v4);
    }
    return true;
}

static bool is_public_ip_str(const char *ip) {
    struct in_addr v4;
    if (inet_pton(AF_INET, ip, &v4) == 1) return is_public_ipv4(&v4);
    struct in6_addr v6;
    if (inet_pton(AF_INET6, ip, &v6) == 1) return is_public_ipv6(&v6);
    return false;
}

static bool ends_with_ci(const char *s, const char *suf) {
    size_t sl = strlen(s), xl = strlen(suf);
    return sl >= xl && strcasecmp(s + sl - xl, suf) == 0;
}

static bool safe_url_pin(const char *u, char *host_out, size_t hsz, int *port_out,
                         char *ip_out, size_t ipsz, bool *is_literal_out) {
    char scheme[16], host[256];
    int port = 443;
    if (!parse_url_parts(u, scheme, sizeof(scheme), host, sizeof(host), &port)) return false;
    if (strcmp(host, "localhost") == 0 || ends_with_ci(host, ".local") ||
        ends_with_ci(host, ".internal") || ends_with_ci(host, ".lan")) return false;

    if (host_out && hsz > 0) snprintf(host_out, hsz, "%s", host);
    if (port_out) *port_out = port;
    if (is_literal_out) *is_literal_out = false;
    if (ip_out && ipsz > 0) ip_out[0] = '\0';

    struct in_addr v4;
    struct in6_addr v6;
    if (inet_pton(AF_INET, host, &v4) == 1) {
        if (!is_public_ipv4(&v4)) return false;
        if (is_literal_out) *is_literal_out = true;
        if (ip_out && ipsz > 0) snprintf(ip_out, ipsz, "%s", host);
        return true;
    }
    if (inet_pton(AF_INET6, host, &v6) == 1) {
        if (!is_public_ipv6(&v6)) return false;
        if (is_literal_out) *is_literal_out = true;
        if (ip_out && ipsz > 0) snprintf(ip_out, ipsz, "%s", host);
        return true;
    }

    char portstr[16];
    snprintf(portstr, sizeof(portstr), "%d", port > 0 && port < 65536 ? port : 443);
    struct addrinfo hints, *res = NULL;
    memset(&hints, 0, sizeof(hints));
    hints.ai_socktype = SOCK_STREAM;
    if (getaddrinfo(host, portstr, &hints, &res) != 0 || !res) return false;

    bool ok = true;
    int seen = 0;
    char picked_v4[INET6_ADDRSTRLEN] = "";
    char picked_any[INET6_ADDRSTRLEN] = "";
    for (struct addrinfo *ai = res; ai; ai = ai->ai_next) {
        char buf[INET6_ADDRSTRLEN] = "";
        if (ai->ai_family == AF_INET) {
            seen++;
            struct in_addr *a4 = &((struct sockaddr_in *)ai->ai_addr)->sin_addr;
            if (!is_public_ipv4(a4)) { ok = false; break; }
            if (inet_ntop(AF_INET, a4, buf, sizeof(buf))) {
                if (!picked_v4[0]) snprintf(picked_v4, sizeof(picked_v4), "%s", buf);
                if (!picked_any[0]) snprintf(picked_any, sizeof(picked_any), "%s", buf);
            }
        } else if (ai->ai_family == AF_INET6) {
            seen++;
            struct in6_addr *a6 = &((struct sockaddr_in6 *)ai->ai_addr)->sin6_addr;
            if (!is_public_ipv6(a6)) { ok = false; break; }
            if (inet_ntop(AF_INET6, a6, buf, sizeof(buf))) {
                if (!picked_any[0]) snprintf(picked_any, sizeof(picked_any), "%s", buf);
            }
        }
    }
    freeaddrinfo(res);
    if (ok && seen > 0 && ip_out && ipsz > 0) {
        const char *pick = picked_v4[0] ? picked_v4 : picked_any;
        snprintf(ip_out, ipsz, "%s", pick);
    }
    return ok && seen > 0;
}

static bool safe_url(const char *u) {
    return safe_url_pin(u, NULL, 0, NULL, NULL, 0, NULL);
}

static bool has_sensitive_query(const char *u) {
    static const char *keys[] = {
        "token=", "access_token=", "auth=", "api_key=", "apikey=", "key=",
        "secret=", "password=", "passwd=", "session=", "sid=", "sig=",
        "signature=", "code=", "jwt=", "bearer=", "reset=", "verify=", "nonce=",
        NULL
    };
    const char *q = strchr(u, '?');
    if (!q) return false;
    q++;
    const char *frag = strchr(q, '#');
    size_t qlen = frag ? (size_t)(frag - q) : strlen(q);
    for (size_t i = 0; i < qlen; i++) {
        if (i == 0 || q[i - 1] == '&') {
            for (int k = 0; keys[k]; k++) {
                size_t kl = strlen(keys[k]);
                if (qlen - i >= kl && strncasecmp(q + i, keys[k], kl) == 0) return true;
            }
        }
    }
    return false;
}

static void apex_domain(const char *host, char *out, size_t osz) {
    static const char *multi_tlds[] = {
        "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk", "net.uk",
        "com.au", "net.au", "org.au", "co.jp", "ne.jp", "or.jp",
        "co.nz", "com.br", "com.eg", "org.eg", "edu.eg", "gov.eg",
        "co.in", "com.mx", "co.za", "co.kr", "com.cn", "com.tw",
        "com.hk", "co.id", "com.tr", "com.sa", "com.ae", "com.sg",
        "com.ar", "com.pl", "com.ua", "co.il", "com.pk", "com.my",
        NULL
    };
    static const char *shared_hosts[] = {
        "github.io", "gitlab.io", "vercel.app", "netlify.app", "pages.dev",
        "blogspot.com", "wordpress.com", "medium.com", "notion.site",
        "web.app", "firebaseapp.com", "onrender.com", "railway.app",
        "fly.dev", "substack.com", "itch.io", "glitch.me", "replit.app",
        "readthedocs.io", "deno.dev", "workers.dev", "hf.space",
        NULL
    };
    int dots = 0;
    for (const char *p = host; *p; p++) if (*p == '.') dots++;
    if (dots <= 1) { snprintf(out, osz, "%s", host); return; }

    /* Find last2 & last3 dot boundaries */
    const char *p1 = strrchr(host, '.');
    const char *p2 = NULL, *p3 = NULL;
    if (p1 && p1 > host) {
        for (const char *q = p1 - 1; q >= host; q--) {
            if (*q == '.') { p2 = q; break; }
        }
    }
    if (p2 && p2 > host) {
        for (const char *q = p2 - 1; q >= host; q--) {
            if (*q == '.') { p3 = q; break; }
        }
    }
    const char *last2 = p2 ? (p2 + 1) : host;
    for (int i = 0; shared_hosts[i]; i++) {
        if (strcasecmp(last2, shared_hosts[i]) == 0) { snprintf(out, osz, "%s", host); return; }
    }
    for (int i = 0; multi_tlds[i]; i++) {
        if (strcasecmp(last2, multi_tlds[i]) == 0) {
            snprintf(out, osz, "%s", p3 ? (p3 + 1) : host);
            return;
        }
    }
    snprintf(out, osz, "%s", last2);
}

static void resolve_url(const char *base, const char *rel, char *out, size_t osz) {
    while (*rel && isspace((unsigned char)*rel)) rel++;
    if (!*rel || strncasecmp(rel, "data:", 5) == 0 || strncasecmp(rel, "javascript:", 11) == 0) {
        out[0] = '\0';
        return;
    }
    if (strncasecmp(rel, "http://", 7) == 0 || strncasecmp(rel, "https://", 8) == 0) {
        snprintf(out, osz, "%s", rel);
        return;
    }
    char scheme[16], host[256];
    int port = 443;
    if (!parse_url_parts(base, scheme, sizeof(scheme), host, sizeof(host), &port)) {
        out[0] = '\0';
        return;
    }
    if (strncmp(rel, "//", 2) == 0) {
        snprintf(out, osz, "%s:%s", scheme, rel);
        return;
    }
    char origin[320];
    if ((strcmp(scheme, "https") == 0 && port == 443) || (strcmp(scheme, "http") == 0 && port == 80)) {
        snprintf(origin, sizeof(origin), "%s://%s", scheme, host);
    } else {
        snprintf(origin, sizeof(origin), "%s://%s:%d", scheme, host, port);
    }
    if (rel[0] == '/') {
        snprintf(out, osz, "%s%s", origin, rel);
        return;
    }
    const char *path = strstr(base, "://");
    path = path ? strchr(path + 3, '/') : NULL;
    if (!path) {
        snprintf(out, osz, "%s/%s", origin, rel);
        return;
    }
    const char *slash = strrchr(path, '/');
    size_t dlen = slash ? (size_t)(slash - path + 1) : 1;
    snprintf(out, osz, "%s%.*s%s", origin, (int)dlen, path, rel);
}

/* ---- HTML entity decode (common entities + UTF-8 numeric) ---- */
static void append_utf8(unsigned long cp, char *out, size_t osz, size_t *j) {
    if (cp == 0 || cp > 0x10FFFFUL || (cp >= 0xD800UL && cp <= 0xDFFFUL)) return;
    if (cp < 0x80UL) {
        if (*j + 1 < osz) out[(*j)++] = (char)cp;
    } else if (cp < 0x800UL) {
        if (*j + 2 < osz) {
            out[(*j)++] = (char)(0xC0UL | (cp >> 6));
            out[(*j)++] = (char)(0x80UL | (cp & 0x3FUL));
        }
    } else if (cp < 0x10000UL) {
        if (*j + 3 < osz) {
            out[(*j)++] = (char)(0xE0UL | (cp >> 12));
            out[(*j)++] = (char)(0x80UL | ((cp >> 6) & 0x3FUL));
            out[(*j)++] = (char)(0x80UL | (cp & 0x3FUL));
        }
    } else {
        if (*j + 4 < osz) {
            out[(*j)++] = (char)(0xF0UL | (cp >> 18));
            out[(*j)++] = (char)(0x80UL | ((cp >> 12) & 0x3FUL));
            out[(*j)++] = (char)(0x80UL | ((cp >> 6) & 0x3FUL));
            out[(*j)++] = (char)(0x80UL | (cp & 0x3FUL));
        }
    }
}

static void html_unescape(const char *in, char *out, size_t osz) {
    size_t j = 0;
    for (size_t i = 0; in[i] && j + 1 < osz; ) {
        if (in[i] == '&') {
            if (strncasecmp(in + i, "&amp;", 5) == 0)  { out[j++] = '&'; i += 5; continue; }
            if (strncasecmp(in + i, "&lt;", 4) == 0)   { out[j++] = '<'; i += 4; continue; }
            if (strncasecmp(in + i, "&gt;", 4) == 0)   { out[j++] = '>'; i += 4; continue; }
            if (strncasecmp(in + i, "&quot;", 6) == 0) { out[j++] = '"'; i += 6; continue; }
            if (strncasecmp(in + i, "&#39;", 5) == 0 || strncasecmp(in + i, "&apos;", 6) == 0) {
                out[j++] = '\'';
                i += (in[i + 1] == '#') ? 5 : 6;
                continue;
            }
            if (in[i + 1] == '#') {
                char *semi = strchr(in + i + 2, ';');
                if (semi && (semi - (in + i)) <= 12) {
                    char *ep = NULL;
                    unsigned long cp = 0;
                    if (in[i + 2] == 'x' || in[i + 2] == 'X') cp = strtoul(in + i + 3, &ep, 16);
                    else cp = strtoul(in + i + 2, &ep, 10);
                    if (ep == semi && cp >= 0x20UL && cp <= 0x10FFFFUL &&
                        !(cp >= 0xD800UL && cp <= 0xDFFFUL)) {
                        append_utf8(cp, out, osz, &j);
                        i = (size_t)(semi - in + 1);
                        continue;
                    }
                }
            }
        }
        out[j++] = in[i++];
    }
    out[j] = '\0';
}

/* ---- libcurl fetcher with manual SSRF-checked redirects ---- */
static size_t curl_write_cb(void *ptr, size_t sz, size_t nmemb, void *userdata) {
    Buffer *b = (Buffer *)userdata;
    size_t add = sz * nmemb;
    if (b->len + add > b->limit) {
        b->truncated = true;
        return 0; /* abort oversized body */
    }
    if (b->len + add + 1 > b->cap) {
        size_t ncap = b->cap ? b->cap * 2 : 16384;
        while (ncap < b->len + add + 1) ncap *= 2;
        if (ncap > b->limit + 1) ncap = b->limit + 1;
        unsigned char *nb = realloc(b->data, ncap);
        if (!nb) return 0;
        b->data = nb;
        b->cap = ncap;
    }
    memcpy(b->data + b->len, ptr, add);
    b->len += add;
    b->data[b->len] = '\0';
    return add;
}

static size_t curl_hdr_cb(char *ptr, size_t sz, size_t nmemb, void *userdata) {
    Buffer *b = (Buffer *)userdata;
    size_t total = sz * nmemb;
    if (total > 13 && strncasecmp(ptr, "content-type:", 13) == 0) {
        const char *v = ptr + 13;
        while ((size_t)(v - ptr) < total && isspace((unsigned char)*v)) v++;
        size_t n = 0;
        while ((size_t)(v + n - ptr) < total && v[n] != '\r' && v[n] != '\n' && n + 1 < sizeof(b->ctype)) {
            b->ctype[n] = (char)tolower((unsigned char)v[n]);
            n++;
        }
        b->ctype[n] = '\0';
    }
    return total;
}

static bool fetch_url(CURL *curl, const char *start_url, size_t max_bytes, const char *accept,
                      long timeout_sec, bool allow_truncated, Buffer *out, char *final_url, size_t fsz) {
    char cur[MAX_URL_LEN];
    snprintf(cur, sizeof(cur), "%s", start_url);
    out->data = NULL;
    out->len = 0;
    out->cap = 0;
    out->limit = max_bytes;
    out->truncated = false;
    out->ctype[0] = '\0';

    struct curl_slist *hdrs = NULL;
    char acc_hdr[256];
    snprintf(acc_hdr, sizeof(acc_hdr), "Accept: %s", accept);
    hdrs = curl_slist_append(hdrs, acc_hdr);
    hdrs = curl_slist_append(hdrs, "Accept-Language: en-US,en;q=0.8");

    bool ok = false;
    for (int hop = 0; hop <= MAX_REDIRECTS; hop++) {
        char host[256] = "", ip[INET6_ADDRSTRLEN] = "";
        int port = 443;
        bool is_literal = false;
        if (!safe_url_pin(cur, host, sizeof(host), &port, ip, sizeof(ip), &is_literal)) break;

        struct curl_slist *resolve = NULL;
        if (!is_literal && ip[0]) {
            char r_entry[384];
            if (strchr(ip, ':')) {
                snprintf(r_entry, sizeof(r_entry), "%s:%d:[%s]", host, port, ip);
            } else {
                snprintf(r_entry, sizeof(r_entry), "%s:%d:%s", host, port, ip);
            }
            resolve = curl_slist_append(resolve, r_entry);
        }

        free(out->data);
        out->data = NULL;
        out->len = 0;
        out->cap = 0;
        out->truncated = false;
        out->ctype[0] = '\0';

        curl_easy_reset(curl);
        curl_easy_setopt(curl, CURLOPT_URL, cur);
        if (resolve) curl_easy_setopt(curl, CURLOPT_RESOLVE, resolve);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, USER_AGENT);
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, hdrs);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, curl_write_cb);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, out);
        curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, curl_hdr_cb);
        curl_easy_setopt(curl, CURLOPT_HEADERDATA, out);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 0L);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeout_sec);
        curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, timeout_sec);
        curl_easy_setopt(curl, CURLOPT_ACCEPT_ENCODING, "");
#if LIBCURL_VERSION_NUM >= 0x075500
        curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, "http,https");
#else
        curl_easy_setopt(curl, CURLOPT_PROTOCOLS, CURLPROTO_HTTP | CURLPROTO_HTTPS);
#endif
        curl_easy_setopt(curl, CURLOPT_SSL_VERIFYPEER, 1L);
        curl_easy_setopt(curl, CURLOPT_SSL_VERIFYHOST, 2L);

        CURLcode rc = curl_easy_perform(curl);
        curl_easy_setopt(curl, CURLOPT_RESOLVE, NULL);
        curl_slist_free_all(resolve);

        /* Defense-in-depth check on connected peer IP */
        char *peer_ip = NULL;
        if (curl_easy_getinfo(curl, CURLINFO_PRIMARY_IP, &peer_ip) == CURLE_OK && peer_ip && peer_ip[0]) {
            if (!is_public_ip_str(peer_ip)) break;
        }

        bool trunc_ok = (rc == CURLE_WRITE_ERROR && allow_truncated && out->truncated && out->len > 0);
        if (rc != CURLE_OK && !trunc_ok) break;
        long code = 0;
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &code);
        if (code >= 300 && code < 400) {
            char *loc = NULL;
            if (curl_easy_getinfo(curl, CURLINFO_REDIRECT_URL, &loc) != CURLE_OK || !loc || !loc[0]) break;
            char next[MAX_URL_LEN];
            resolve_url(cur, loc, next, sizeof(next));
            if (!next[0]) break;
            snprintf(cur, sizeof(cur), "%s", next);
            continue;
        }
        if (code >= 200 && code < 300 && out->data && out->len > 0) {
            if (out->truncated && !allow_truncated) break;
            ok = true;
            if (final_url && fsz > 0) snprintf(final_url, fsz, "%s", cur);
        }
        break;
    }

    curl_slist_free_all(hdrs);
    if (!ok) {
        free(out->data);
        out->data = NULL;
        out->len = 0;
        out->cap = 0;
    }
    return ok;
}

/* ---- Image decoders (PNG / JPEG / WebP / ICO / safe SVG via rsvg-convert) ---- */
static bool has_magic_png(const unsigned char *b, size_t n) {
    static const unsigned char sig[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
    return n >= 8 && memcmp(b, sig, 8) == 0;
}
static bool has_magic_jpeg(const unsigned char *b, size_t n) {
    return n >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;
}
static bool has_magic_webp(const unsigned char *b, size_t n) {
    return n >= 12 && memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0;
}
static bool has_magic_ico(const unsigned char *b, size_t n) {
    return n >= 6 && b[0] == 0 && b[1] == 0 && b[2] == 1 && b[3] == 0;
}

typedef struct { const unsigned char *data; size_t size, pos; } MemReader;
static void png_mem_read(png_structp p, png_bytep out, png_size_t cnt) {
    MemReader *r = (MemReader *)png_get_io_ptr(p);
    if (!r || r->pos + cnt > r->size) { png_error(p, "eof"); return; }
    memcpy(out, r->data + r->pos, cnt);
    r->pos += cnt;
}

static bool decode_png_mem(const unsigned char *data, size_t size, Image *out) {
    png_structp png = png_create_read_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
    if (!png) return false;
    png_infop info = png_create_info_struct(png);
    if (!info) { png_destroy_read_struct(&png, NULL, NULL); return false; }
    png_bytep *rows = NULL;
    unsigned char *rgba = NULL;
    MemReader mr = {data, size, 0};
    if (setjmp(png_jmpbuf(png))) {
        free(rows); free(rgba);
        png_destroy_read_struct(&png, &info, NULL);
        return false;
    }
    png_set_read_fn(png, &mr, png_mem_read);
    png_read_info(png, info);
    png_uint_32 w = png_get_image_width(png, info);
    png_uint_32 h = png_get_image_height(png, info);
    int ctype = png_get_color_type(png, info);
    int bdepth = png_get_bit_depth(png, info);
    if (w == 0 || h == 0 || (unsigned long)w * h > MAX_PIXELS) {
        png_destroy_read_struct(&png, &info, NULL);
        return false;
    }
    if (bdepth == 16) png_set_strip_16(png);
    if (ctype == PNG_COLOR_TYPE_PALETTE) png_set_palette_to_rgb(png);
    if (ctype == PNG_COLOR_TYPE_GRAY && bdepth < 8) png_set_expand_gray_1_2_4_to_8(png);
    if (png_get_valid(png, info, PNG_INFO_tRNS)) png_set_tRNS_to_alpha(png);
    if (ctype == PNG_COLOR_TYPE_GRAY || ctype == PNG_COLOR_TYPE_GRAY_ALPHA) png_set_gray_to_rgb(png);
    if (ctype == PNG_COLOR_TYPE_RGB || ctype == PNG_COLOR_TYPE_GRAY || ctype == PNG_COLOR_TYPE_PALETTE)
        png_set_filler(png, 0xFF, PNG_FILLER_AFTER);
    png_read_update_info(png, info);

    size_t rb = (size_t)w * 4;
    rgba = malloc(rb * h);
    rows = malloc(sizeof(png_bytep) * h);
    if (!rgba || !rows) { free(rows); free(rgba); png_destroy_read_struct(&png, &info, NULL); return false; }
    for (png_uint_32 y = 0; y < h; y++) rows[y] = rgba + (size_t)y * rb;
    png_read_image(png, rows);
    free(rows);
    png_destroy_read_struct(&png, &info, NULL);
    out->w = (int)w; out->h = (int)h; out->has_alpha = true; out->rgba = rgba;
    return true;
}

struct JpegErr { struct jpeg_error_mgr pub; jmp_buf env; };
static void jpeg_err_exit(j_common_ptr c) { longjmp(((struct JpegErr *)c->err)->env, 1); }

static bool decode_jpeg_mem(const unsigned char *data, size_t size, Image *out) {
    struct jpeg_decompress_struct cinfo;
    struct JpegErr jerr;
    unsigned char *rgba = NULL, *row = NULL;
    cinfo.err = jpeg_std_error(&jerr.pub);
    jerr.pub.error_exit = jpeg_err_exit;
    if (setjmp(jerr.env)) { free(row); free(rgba); jpeg_destroy_decompress(&cinfo); return false; }
    jpeg_create_decompress(&cinfo);
    jpeg_mem_src(&cinfo, data, size);
    if (jpeg_read_header(&cinfo, TRUE) != JPEG_HEADER_OK) { jpeg_destroy_decompress(&cinfo); return false; }
    cinfo.out_color_space = JCS_RGB;
    jpeg_start_decompress(&cinfo);
    unsigned long w = cinfo.output_width, h = cinfo.output_height;
    if (w == 0 || h == 0 || w * h > MAX_PIXELS) { jpeg_destroy_decompress(&cinfo); return false; }
    rgba = malloc(w * h * 4);
    row = malloc(w * 3);
    if (!rgba || !row) { free(row); free(rgba); jpeg_destroy_decompress(&cinfo); return false; }
    while (cinfo.output_scanline < h) {
        unsigned long y = cinfo.output_scanline;
        JSAMPROW ptrs[1] = {row};
        jpeg_read_scanlines(&cinfo, ptrs, 1);
        unsigned char *dst = rgba + y * w * 4;
        for (unsigned long x = 0; x < w; x++) {
            dst[x * 4 + 0] = row[x * 3 + 0];
            dst[x * 4 + 1] = row[x * 3 + 1];
            dst[x * 4 + 2] = row[x * 3 + 2];
            dst[x * 4 + 3] = 255;
        }
    }
    jpeg_finish_decompress(&cinfo);
    jpeg_destroy_decompress(&cinfo);
    free(row);
    out->w = (int)w; out->h = (int)h; out->has_alpha = false; out->rgba = rgba;
    return true;
}

static bool decode_webp_mem(const unsigned char *data, size_t size, Image *out) {
    int w = 0, h = 0;
    if (!WebPGetInfo(data, size, &w, &h) || w <= 0 || h <= 0 || (unsigned long)w * h > MAX_PIXELS) return false;
    unsigned char *raw = WebPDecodeRGBA(data, size, &w, &h);
    if (!raw) return false;
    unsigned char *rgba = malloc((size_t)w * h * 4);
    if (!rgba) { WebPFree(raw); return false; }
    memcpy(rgba, raw, (size_t)w * h * 4);
    WebPFree(raw);
    out->w = w; out->h = h; out->has_alpha = true; out->rgba = rgba;
    return true;
}

static uint16_t rd_le16(const unsigned char *b) { return (uint16_t)(b[0] | ((uint16_t)b[1] << 8)); }
static uint32_t rd_le32(const unsigned char *b) {
    return (uint32_t)b[0] | ((uint32_t)b[1] << 8) | ((uint32_t)b[2] << 16) | ((uint32_t)b[3] << 24);
}

/* Native multi-size ICO decoder: picks largest embedded PNG or 32-bit BMP DIB frame! */
static bool decode_ico_mem(const unsigned char *data, size_t size, Image *out) {
    if (!has_magic_ico(data, size)) return false;
    uint16_t count = rd_le16(data + 4);
    if (count == 0 || count > 32 || 6 + (size_t)count * 16 > size) return false;

    int best_idx = -1;
    unsigned int best_area = 0;
    for (int i = 0; i < count; i++) {
        const unsigned char *ent = data + 6 + (size_t)i * 16;
        unsigned int w = ent[0] ? ent[0] : 256;
        unsigned int h = ent[1] ? ent[1] : 256;
        uint32_t sz = rd_le32(ent + 8);
        uint32_t off = rd_le32(ent + 12);
        if ((uint64_t)off + sz > size || sz < 16) continue;
        unsigned int area = w * h;
        if (area >= best_area) { best_area = area; best_idx = i; }
    }
    if (best_idx < 0) return false;

    const unsigned char *ent = data + 6 + (size_t)best_idx * 16;
    uint32_t sz = rd_le32(ent + 8);
    uint32_t off = rd_le32(ent + 12);
    const unsigned char *frame = data + off;

    if (has_magic_png(frame, sz)) return decode_png_mem(frame, sz, out);

    /* Fallback: 32-bit / 24-bit uncompressed BI_RGB BMP DIB */
    if (sz < 40) return false;
    uint32_t hdr_sz = rd_le32(frame);
    int32_t bw = (int32_t)rd_le32(frame + 4);
    int32_t bh_tot = (int32_t)rd_le32(frame + 8);
    uint16_t bpp = rd_le16(frame + 14);
    uint32_t comp = rd_le32(frame + 16);
    int w = bw, h = (bh_tot < 0 ? -bh_tot : bh_tot) / 2;
    if (hdr_sz < 40 || comp != 0 || w <= 0 || h <= 0 || w > 512 || h > 512) return false;
    if (bpp != 32 && bpp != 24) return false;

    size_t row_stride = (((size_t)w * bpp + 31) / 32) * 4;
    if ((size_t)hdr_sz + row_stride * (size_t)h > sz) return false;

    unsigned char *rgba = malloc((size_t)w * h * 4);
    if (!rgba) return false;
    const unsigned char *px = frame + hdr_sz;
    for (int y = 0; y < h; y++) {
        int sy = bh_tot > 0 ? (h - 1 - y) : y;
        const unsigned char *srow = px + (size_t)sy * row_stride;
        unsigned char *drow = rgba + (size_t)y * w * 4;
        for (int x = 0; x < w; x++) {
            if (bpp == 32) {
                drow[x * 4 + 0] = srow[x * 4 + 2];
                drow[x * 4 + 1] = srow[x * 4 + 1];
                drow[x * 4 + 2] = srow[x * 4 + 0];
                drow[x * 4 + 3] = srow[x * 4 + 3];
            } else {
                drow[x * 4 + 0] = srow[x * 3 + 2];
                drow[x * 4 + 1] = srow[x * 3 + 1];
                drow[x * 4 + 2] = srow[x * 3 + 0];
                drow[x * 4 + 3] = 255;
            }
        }
    }
    out->w = w; out->h = h; out->has_alpha = true; out->rgba = rgba;
    return true;
}

static bool ci_contains(const char *hay, size_t hlen, const char *needle) {
    size_t nl = strlen(needle);
    if (nl > hlen) return false;
    for (size_t i = 0; i <= hlen - nl; i++) {
        if (strncasecmp(hay + i, needle, nl) == 0) return true;
    }
    return false;
}

static bool ci_starts_with(const char *s, size_t rem, const char *prefix) {
    size_t pl = strlen(prefix);
    return rem >= pl && strncasecmp(s, prefix, pl) == 0;
}

static bool has_external_ref(const char *s, size_t len) {
    for (size_t i = 0; i < len; i++) {
        if (i + 4 <= len && strncasecmp(s + i, "href", 4) == 0 &&
            (i == 0 || !((unsigned char)s[i - 1] == '-' || (unsigned char)s[i - 1] == '_'))) {
            size_t j = i + 4;
            while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
            if (j < len && s[j] == '=') {
                j++;
                while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
                if (j < len && (s[j] == '"' || s[j] == '\'')) j++;
                while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
                const char *v = s + j;
                size_t rem = len - j;
                if (ci_starts_with(v, rem, "http:") || ci_starts_with(v, rem, "https:") ||
                    ci_starts_with(v, rem, "file:") || ci_starts_with(v, rem, "ftp:") ||
                    ci_starts_with(v, rem, "//")) {
                    return true;
                }
            }
        }
        if (i + 3 <= len && strncasecmp(s + i, "url", 3) == 0 &&
            (i == 0 || !(isalnum((unsigned char)s[i - 1]) || s[i - 1] == '-' || s[i - 1] == '_'))) {
            size_t j = i + 3;
            while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
            if (j < len && s[j] == '(') {
                j++;
                while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
                if (j < len && (s[j] == '"' || s[j] == '\'')) j++;
                while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
                const char *v = s + j;
                size_t rem = len - j;
                if (ci_starts_with(v, rem, "http:") || ci_starts_with(v, rem, "https:") ||
                    ci_starts_with(v, rem, "file:") || ci_starts_with(v, rem, "ftp:") ||
                    ci_starts_with(v, rem, "//")) {
                    return true;
                }
            }
        }
    }
    return false;
}

static bool has_doctype_system(const char *s, size_t len) {
    for (size_t i = 0; i + 9 <= len; i++) {
        if (strncasecmp(s + i, "<!doctype", 9) != 0) continue;
        size_t j = i + 9;
        int depth = 1;
        while (j < len && depth > 0) {
            if (s[j] == '<') depth++;
            else if (s[j] == '>') depth--;
            else if (depth == 1 && j + 6 <= len && strncasecmp(s + j, "system", 6) == 0) {
                char prev = s[j - 1];
                char next = (j + 6 < len) ? s[j + 6] : '>';
                bool left_ws = (prev == ' ' || prev == '\t' || prev == '\r' || prev == '\n');
                bool right_ws = (next == ' ' || next == '\t' || next == '\r' || next == '\n' || next == '"' || next == '\'');
                if (left_ws && right_ws) return true;
            }
            j++;
        }
    }
    return false;
}

static bool is_safe_svg(const unsigned char *data, size_t len) {
    if (!data || len < 20 || len > MAX_SVG_BYTES) return false;
    size_t i = 0;
    while (i < len && i < 64 && (data[i] == ' ' || data[i] == '\t' || data[i] == '\r' || data[i] == '\n')) i++;
    const char *s = (const char *)data + i;
    size_t rem = len - i;
    if (!(rem >= 4 && strncasecmp(s, "<svg", 4) == 0) &&
        !(rem >= 5 && strncasecmp(s, "<?xml", 5) == 0 && ci_contains(s, rem < 1024 ? rem : 1024, "<svg"))) {
        return false;
    }
    if (ci_contains((const char *)data, len, "<!entity")) return false;
    if (has_doctype_system((const char *)data, len)) return false;
    if (has_external_ref((const char *)data, len)) return false;
    return true;
}

static bool waitpid_timeout(pid_t pid, const struct timespec *deadline, int *status_out) {
    for (;;) {
        pid_t r = waitpid(pid, status_out, WNOHANG);
        if (r == pid) return true;
        if (r < 0) {
            if (errno == EINTR) continue;
            return false;
        }
        struct timespec now;
        clock_gettime(CLOCK_MONOTONIC, &now);
        if (now.tv_sec > deadline->tv_sec ||
            (now.tv_sec == deadline->tv_sec && now.tv_nsec >= deadline->tv_nsec)) {
            kill(pid, SIGKILL);
            while (waitpid(pid, status_out, 0) < 0 && errno == EINTR) {}
            return false;
        }
        struct timespec nap = {0, 10 * 1000 * 1000};
        nanosleep(&nap, NULL);
    }
}

static bool decode_svg_via_rsvg(const unsigned char *data, size_t len, Image *out) {
    if (!is_safe_svg(data, len)) return false;
    char tmp[] = "/tmp/.dotz-svg-XXXXXX";
    int in_fd = mkstemp(tmp);
    if (in_fd < 0) return false;
    (void)fchmod(in_fd, 0600);
    size_t sent = 0;
    while (sent < len) {
        ssize_t w = write(in_fd, data + sent, len - sent);
        if (w <= 0) {
            if (w < 0 && errno == EINTR) continue;
            close(in_fd); unlink(tmp); return false;
        }
        sent += (size_t)w;
    }
    if (lseek(in_fd, 0, SEEK_SET) != 0) { close(in_fd); unlink(tmp); return false; }

    int out_p[2];
    if (pipe(out_p) != 0) { close(in_fd); unlink(tmp); return false; }
    pid_t pid = fork();
    if (pid < 0) { close(in_fd); unlink(tmp); close(out_p[0]); close(out_p[1]); return false; }
    if (pid == 0) {
        dup2(in_fd, STDIN_FILENO);
        dup2(out_p[1], STDOUT_FILENO);
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) { dup2(devnull, STDERR_FILENO); close(devnull); }
        close(in_fd); close(out_p[0]); close(out_p[1]);
        char *argv[] = {"rsvg-convert", "-w", "128", "-h", "128", "-a", "-f", "png", NULL};
        execvp("rsvg-convert", argv);
        _exit(127);
    }
    close(in_fd);
    close(out_p[1]);

    int fl = fcntl(out_p[0], F_GETFL, 0);
    if (fl >= 0) (void)fcntl(out_p[0], F_SETFL, fl | O_NONBLOCK);

    struct timespec deadline;
    clock_gettime(CLOCK_MONOTONIC, &deadline);
    deadline.tv_sec += 5;

    unsigned char *png = malloc(65536);
    size_t cap = 65536, plen = 0;
    bool timed_out = false;
    while (png) {
        struct timespec now;
        clock_gettime(CLOCK_MONOTONIC, &now);
        long rem_ms = (deadline.tv_sec - now.tv_sec) * 1000L +
                      (deadline.tv_nsec - now.tv_nsec) / 1000000L;
        if (rem_ms <= 0) { timed_out = true; break; }
        struct pollfd pfd = {out_p[0], POLLIN, 0};
        int pr = poll(&pfd, 1, (int)(rem_ms > 5000L ? 5000L : rem_ms));
        if (pr < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (pr == 0) { timed_out = true; break; }
        ssize_t r = read(out_p[0], png + plen, cap - plen);
        if (r > 0) {
            plen += (size_t)r;
            if (plen >= cap) {
                if (cap >= MAX_IMG_BYTES) break;
                cap *= 2;
                unsigned char *np = realloc(png, cap);
                if (!np) { free(png); png = NULL; plen = 0; break; }
                png = np;
            }
        } else if (r == 0) {
            break;
        } else if (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) {
            break;
        }
    }
    close(out_p[0]);
    int st = 0;
    bool reaped = false;
    if (timed_out) {
        kill(pid, SIGKILL);
        while (waitpid(pid, &st, 0) < 0 && errno == EINTR) {}
    } else {
        reaped = waitpid_timeout(pid, &deadline, &st);
    }
    unlink(tmp);
    bool ok = reaped && !timed_out && WIFEXITED(st) && WEXITSTATUS(st) == 0 && png && plen > 32 && decode_png_mem(png, plen, out);
    free(png);
    return ok;
}

static bool decode_square_icon(const unsigned char *data, size_t len, const char *ctype, const char *url, Image *out) {
    if (!data || len < 32) return false;
    if (strstr(ctype, "html") || strstr(ctype, "json")) return false;
    if (has_magic_png(data, len)) {
        if (!decode_png_mem(data, len, out)) return false;
    } else if (has_magic_jpeg(data, len)) {
        if (!decode_jpeg_mem(data, len, out)) return false;
    } else if (has_magic_webp(data, len)) {
        if (!decode_webp_mem(data, len, out)) return false;
    } else if (has_magic_ico(data, len)) {
        if (!decode_ico_mem(data, len, out)) return false;
    } else if (strstr(ctype, "svg") || ends_with_ci(url, ".svg") || is_safe_svg(data, len)) {
        if (!decode_svg_via_rsvg(data, len, out)) return false;
    } else {
        return false;
    }
    if (out->w < 12 || out->h < 12) { img_free(out); return false; }
    double ratio = (double)out->w / (double)out->h;
    /* Strictly reject wide og:image banners as row icons! */
    if (ratio < 0.62 || ratio > 1.62) { img_free(out); return false; }
    return true;
}

/* ---- Scale & square-fit icon + darkIcon detection ---- */
static void analyze_icon(const Image *im, bool *has_alpha, bool *dark_icon) {
    unsigned long total = 0, trans = 0, opaque = 0;
    double lum_sum = 0.0;
    int sx = im->w > 32 ? im->w / 32 : 1;
    int sy = im->h > 32 ? im->h / 32 : 1;
    for (int y = 0; y < im->h; y += sy) {
        const unsigned char *row = im->rgba + (size_t)y * im->w * 4;
        for (int x = 0; x < im->w; x += sx) {
            total++;
            unsigned char a = row[x * 4 + 3];
            if (a < 200) trans++;
            if (a >= 64) {
                lum_sum += (0.2126 * row[x * 4 + 0] + 0.7152 * row[x * 4 + 1] + 0.0722 * row[x * 4 + 2]) / 255.0;
                opaque++;
            }
        }
    }
    *has_alpha = total > 0 && ((double)trans / (double)total) > 0.06;
    double avg_lum = opaque > 0 ? (lum_sum / (double)opaque) : 0.5;
    *dark_icon = (*has_alpha) && (avg_lum < 0.30);
}

static bool downscale_box(const Image *src, int dw, int dh, Image *dst) {
    unsigned char *rgba = malloc((size_t)dw * dh * 4);
    if (!rgba) return false;
    double rx = (double)src->w / (double)dw;
    double ry = (double)src->h / (double)dh;
    for (int y = 0; y < dh; y++) {
        int y0 = (int)floor((double)y * ry), y1 = (int)ceil((double)(y + 1) * ry);
        if (y1 > src->h) y1 = src->h;
        if (y1 <= y0) y1 = y0 + 1;
        for (int x = 0; x < dw; x++) {
            int x0 = (int)floor((double)x * rx), x1 = (int)ceil((double)(x + 1) * rx);
            if (x1 > src->w) x1 = src->w;
            if (x1 <= x0) x1 = x0 + 1;
            unsigned long sr = 0, sg = 0, sb = 0, sa = 0, c = 0;
            for (int yy = y0; yy < y1; yy++) {
                const unsigned char *row = src->rgba + (size_t)yy * src->w * 4;
                for (int xx = x0; xx < x1; xx++) {
                    sr += row[xx * 4 + 0]; sg += row[xx * 4 + 1];
                    sb += row[xx * 4 + 2]; sa += row[xx * 4 + 3];
                    c++;
                }
            }
            unsigned char *o = rgba + ((size_t)y * dw + x) * 4;
            o[0] = (unsigned char)(sr / c); o[1] = (unsigned char)(sg / c);
            o[2] = (unsigned char)(sb / c); o[3] = (unsigned char)(sa / c);
        }
    }
    dst->w = dw; dst->h = dh; dst->has_alpha = src->has_alpha; dst->rgba = rgba;
    return true;
}

static bool save_icon_png(const Image *in, const char *out_path, bool *has_alpha, bool *dark_icon) {
    /* Fit onto transparent square canvas without cropping logo edges */
    int side = in->w > in->h ? in->w : in->h;
    Image sq = {side, side, true, calloc((size_t)side * side, 4)};
    if (!sq.rgba) return false;
    int ox = (side - in->w) / 2, oy = (side - in->h) / 2;
    for (int y = 0; y < in->h; y++) {
        memcpy(sq.rgba + ((size_t)(y + oy) * side + ox) * 4,
               in->rgba + (size_t)y * in->w * 4,
               (size_t)in->w * 4);
    }

    if (side > ICON_TARGET) {
        Image scaled = {0, 0, false, NULL};
        if (downscale_box(&sq, ICON_TARGET, ICON_TARGET, &scaled)) {
            img_free(&sq);
            sq = scaled;
        }
    }

    analyze_icon(&sq, has_alpha, dark_icon);

    char dir[1024], tmp[1100];
    snprintf(dir, sizeof(dir), "%s", out_path);
    char *slash = strrchr(dir, '/');
    if (slash) *slash = '\0'; else strcpy(dir, ".");
    snprintf(tmp, sizeof(tmp), "%s/.dotz-ic-XXXXXX", dir);
    int fd = mkstemp(tmp);
    if (fd < 0) { img_free(&sq); return false; }
    (void)fchmod(fd, 0600);
    FILE *fp = fdopen(fd, "wb");
    if (!fp) { close(fd); unlink(tmp); img_free(&sq); return false; }

    png_structp png = png_create_write_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
    png_infop info = png ? png_create_info_struct(png) : NULL;
    bool ok = false;
    if (png && info && !setjmp(png_jmpbuf(png))) {
        png_init_io(png, fp);
        png_set_compression_level(png, 6);
        png_set_IHDR(png, info, (png_uint_32)sq.w, (png_uint_32)sq.h, 8,
                     PNG_COLOR_TYPE_RGB_ALPHA, PNG_INTERLACE_NONE,
                     PNG_COMPRESSION_TYPE_DEFAULT, PNG_FILTER_TYPE_DEFAULT);
        png_write_info(png, info);
        for (int y = 0; y < sq.h; y++) {
            png_write_row(png, sq.rgba + (size_t)y * sq.w * 4);
        }
        png_write_end(png, NULL);
        ok = true;
    }
    if (png) png_destroy_write_struct(&png, info ? &info : NULL);
    if (fclose(fp) != 0) ok = false;
    if (ok && rename(tmp, out_path) != 0) ok = false;
    if (!ok) unlink(tmp);
    img_free(&sq);
    return ok;
}

static bool save_preview_jpg(const unsigned char *data, size_t len, const char *ctype, const char *out_path) {
    if (!data || len < 256 || strstr(ctype, "svg") || strstr(ctype, "html")) return false;
    Image im = {0, 0, false, NULL};
    bool dec = has_magic_png(data, len) ? decode_png_mem(data, len, &im)
             : has_magic_jpeg(data, len) ? decode_jpeg_mem(data, len, &im)
             : has_magic_webp(data, len) ? decode_webp_mem(data, len, &im)
             : false;
    if (!dec || im.w < 120 || im.h < 80) { img_free(&im); return false; }

    int dw = im.w, dh = im.h;
    if (dw > PREVIEW_MAX_W || dh > PREVIEW_MAX_H) {
        double sx = (double)PREVIEW_MAX_W / (double)dw;
        double sy = (double)PREVIEW_MAX_H / (double)dh;
        double s = sx < sy ? sx : sy;
        dw = (int)floor((double)dw * s + 0.5);
        dh = (int)floor((double)dh * s + 0.5);
        if (dw < 1) dw = 1;
        if (dh < 1) dh = 1;
        Image scaled = {0, 0, false, NULL};
        if (downscale_box(&im, dw, dh, &scaled)) {
            img_free(&im);
            im = scaled;
        }
    }

    char dir[1024], tmp[1100];
    snprintf(dir, sizeof(dir), "%s", out_path);
    char *slash = strrchr(dir, '/');
    if (slash) *slash = '\0'; else strcpy(dir, ".");
    snprintf(tmp, sizeof(tmp), "%s/.dotz-og-XXXXXX", dir);
    int fd = mkstemp(tmp);
    if (fd < 0) { img_free(&im); return false; }
    (void)fchmod(fd, 0600);
    FILE *fp = fdopen(fd, "wb");
    if (!fp) { close(fd); unlink(tmp); img_free(&im); return false; }

    struct jpeg_compress_struct cinfo;
    struct JpegErr jerr;
    unsigned char *row = malloc((size_t)im.w * 3);
    bool ok = false;
    cinfo.err = jpeg_std_error(&jerr.pub);
    jerr.pub.error_exit = jpeg_err_exit;
    if (row && !setjmp(jerr.env)) {
        jpeg_create_compress(&cinfo);
        jpeg_stdio_dest(&cinfo, fp);
        cinfo.image_width = (JDIMENSION)im.w;
        cinfo.image_height = (JDIMENSION)im.h;
        cinfo.input_components = 3;
        cinfo.in_color_space = JCS_RGB;
        jpeg_set_defaults(&cinfo);
        jpeg_set_quality(&cinfo, 84, TRUE);
        jpeg_start_compress(&cinfo, TRUE);
        while (cinfo.next_scanline < cinfo.image_height) {
            const unsigned char *s = im.rgba + (size_t)cinfo.next_scanline * im.w * 4;
            for (int x = 0; x < im.w; x++) {
                row[x * 3 + 0] = s[x * 4 + 0];
                row[x * 3 + 1] = s[x * 4 + 1];
                row[x * 3 + 2] = s[x * 4 + 2];
            }
            JSAMPROW ptrs[1] = {row};
            jpeg_write_scanlines(&cinfo, ptrs, 1);
        }
        jpeg_finish_compress(&cinfo);
        jpeg_destroy_compress(&cinfo);
        ok = true;
    }
    free(row);
    if (fclose(fp) != 0) ok = false;
    if (ok && rename(tmp, out_path) != 0) ok = false;
    if (!ok) unlink(tmp);
    img_free(&im);
    return ok;
}

/* ---- Lightweight HTML tag attribute scanner ---- */
typedef struct {
    int score;
    char url[MAX_URL_LEN];
} RankedCand;

typedef struct {
    char title[160];
    char site[80];
    char manifest[MAX_URL_LEN];
    RankedCand icons[MAX_CANDIDATES];
    int icon_count;
    char og_images[4][MAX_URL_LEN];
    int og_count;
} HtmlInfo;

static bool extract_attr(const char *tag, size_t tlen, const char *name, char *out, size_t osz) {
    size_t nl = strlen(name);
    for (size_t i = 0; i + nl < tlen; i++) {
        if (i > 0) {
            unsigned char prev = (unsigned char)tag[i - 1];
            if (isalnum(prev) || prev == '-' || prev == '_' || prev == ':') continue;
        }
        if (strncasecmp(tag + i, name, nl) != 0) continue;
        size_t j = i + nl;
        while (j < tlen && isspace((unsigned char)tag[j])) j++;
        if (j >= tlen || tag[j] != '=') continue;
        j++;
        while (j < tlen && isspace((unsigned char)tag[j])) j++;
        if (j >= tlen) return false;
        char q = (tag[j] == '"' || tag[j] == '\'') ? tag[j++] : 0;
        char raw[MAX_URL_LEN];
        size_t k = 0;
        while (j < tlen && k + 1 < sizeof(raw)) {
            if (q ? (tag[j] == q) : (isspace((unsigned char)tag[j]) || tag[j] == '>' || tag[j] == '/')) break;
            raw[k++] = tag[j++];
        }
        raw[k] = '\0';
        html_unescape(raw, out, osz);
        return k > 0;
    }
    return false;
}

static int parse_sizes_area(const char *s) {
    if (ci_contains(s, strlen(s), "any")) return 512 * 512;
    int best = 0;
    for (const char *p = s; *p; p++) {
        if (isdigit((unsigned char)*p)) {
            int w = atoi(p);
            while (isdigit((unsigned char)*p)) p++;
            if (*p == 'x' || *p == 'X') {
                int h = atoi(p + 1);
                if (w > 0 && h > 0 && w * h > best) best = w * h;
            }
        }
    }
    return best;
}

static void add_ranked_icon(HtmlInfo *hi, int score, const char *url) {
    if (!url[0]) return;
    for (int i = 0; i < hi->icon_count; i++) {
        if (strcmp(hi->icons[i].url, url) == 0) {
            if (score > hi->icons[i].score) hi->icons[i].score = score;
            return;
        }
    }
    if (hi->icon_count < MAX_CANDIDATES) {
        hi->icons[hi->icon_count].score = score;
        snprintf(hi->icons[hi->icon_count].url, MAX_URL_LEN, "%s", url);
        hi->icon_count++;
        return;
    }
    int min_idx = 0;
    for (int i = 1; i < hi->icon_count; i++) {
        if (hi->icons[i].score < hi->icons[min_idx].score) min_idx = i;
    }
    if (score > hi->icons[min_idx].score) {
        hi->icons[min_idx].score = score;
        snprintf(hi->icons[min_idx].url, MAX_URL_LEN, "%s", url);
    }
}

static void add_og(HtmlInfo *hi, const char *url) {
    if (!url[0] || hi->og_count >= 4) return;
    for (int i = 0; i < hi->og_count; i++) if (strcmp(hi->og_images[i], url) == 0) return;
    snprintf(hi->og_images[hi->og_count++], MAX_URL_LEN, "%s", url);
}

static int cmp_ranked_desc(const void *a, const void *b) {
    return ((const RankedCand *)b)->score - ((const RankedCand *)a)->score;
}

static const char *find_ci_tag(const char *p, const char *end, const char *needle) {
    size_t nl = strlen(needle);
    for (; p + nl <= end; p++) {
        if (strncasecmp(p, needle, nl) == 0) return p;
    }
    return NULL;
}

static void parse_html_info(const char *html, size_t len, const char *base_url, HtmlInfo *hi) {
    memset(hi, 0, sizeof(*hi));
    /* Stop at </head> if present? No, some sites put meta early or after noscript */
    const char *end = html + len;
    for (const char *p = html; p < end; ) {
        const char *lt = memchr(p, '<', (size_t)(end - p));
        if (!lt) break;
        if (end - lt >= 4 && strncmp(lt, "<!--", 4) == 0) {
            const char *ce = find_ci_tag(lt + 4, end, "-->");
            if (!ce) break;
            p = ce + 3;
            continue;
        }
        const char *gt = memchr(lt, '>', (size_t)(end - lt));
        if (!gt) break;
        size_t tlen = (size_t)(gt - lt + 1);

        if (tlen >= 7 && strncasecmp(lt, "<script", 7) == 0 && (lt[7] == '>' || isspace((unsigned char)lt[7]) || lt[7] == '/')) {
            if (!(gt > lt && gt[-1] == '/')) {
                const char *ce = find_ci_tag(gt + 1, end, "</script");
                if (!ce) break;
                const char *cgt = memchr(ce, '>', (size_t)(end - ce));
                p = cgt ? cgt + 1 : end;
                continue;
            }
            p = gt + 1;
            continue;
        }
        if (tlen >= 6 && strncasecmp(lt, "<style", 6) == 0 && (lt[6] == '>' || isspace((unsigned char)lt[6]) || lt[6] == '/')) {
            if (!(gt > lt && gt[-1] == '/')) {
                const char *ce = find_ci_tag(gt + 1, end, "</style");
                if (!ce) break;
                const char *cgt = memchr(ce, '>', (size_t)(end - ce));
                p = cgt ? cgt + 1 : end;
                continue;
            }
            p = gt + 1;
            continue;
        }

        if (tlen >= 5 && strncasecmp(lt, "<link", 5) == 0 && isspace((unsigned char)lt[5])) {
            char rel[128], href[MAX_URL_LEN], sizes[64], type[64], resolved[MAX_URL_LEN];
            rel[0] = href[0] = sizes[0] = type[0] = '\0';
            if (extract_attr(lt, tlen, "rel", rel, sizeof(rel)) &&
                extract_attr(lt, tlen, "href", href, sizeof(href))) {
                resolve_url(base_url, href, resolved, sizeof(resolved));
                if (resolved[0]) {
                    for (char *c = rel; *c; c++) *c = (char)tolower((unsigned char)*c);
                    if (strstr(rel, "manifest") && !hi->manifest[0]) {
                        snprintf(hi->manifest, MAX_URL_LEN, "%s", resolved);
                    } else if (strstr(rel, "apple-touch-icon")) {
                        extract_attr(lt, tlen, "sizes", sizes, sizeof(sizes));
                        int area = parse_sizes_area(sizes);
                        add_ranked_icon(hi, 1000000 + (area ? area : 180 * 180), resolved);
                    } else if (strstr(rel, "fluid-icon")) {
                        add_ranked_icon(hi, 950000, resolved);
                    } else if (strstr(rel, "icon")) {
                        extract_attr(lt, tlen, "sizes", sizes, sizeof(sizes));
                        extract_attr(lt, tlen, "type", type, sizeof(type));
                        int area = parse_sizes_area(sizes);
                        bool is_svg = ci_contains(type, strlen(type), "svg") || ends_with_ci(resolved, ".svg");
                        add_ranked_icon(hi, is_svg ? 920000 : (area >= 64 * 64 ? 850000 + area : 700000 + area), resolved);
                    }
                }
            }
        } else if (tlen >= 5 && strncasecmp(lt, "<meta", 5) == 0 && isspace((unsigned char)lt[5])) {
            char prop[128], name[128], content[MAX_URL_LEN];
            prop[0] = name[0] = content[0] = '\0';
            extract_attr(lt, tlen, "property", prop, sizeof(prop));
            extract_attr(lt, tlen, "name", name, sizeof(name));
            if (extract_attr(lt, tlen, "content", content, sizeof(content))) {
                if (strcasecmp(prop, "og:title") == 0 && !hi->title[0]) {
                    snprintf(hi->title, sizeof(hi->title), "%.159s", content);
                } else if (strcasecmp(prop, "og:site_name") == 0 && !hi->site[0]) {
                    snprintf(hi->site, sizeof(hi->site), "%.79s", content);
                } else if (strcasecmp(prop, "og:image") == 0 || strcasecmp(prop, "og:image:secure_url") == 0 ||
                           strcasecmp(name, "twitter:image") == 0 || strcasecmp(name, "twitter:image:src") == 0) {
                    char resolved[MAX_URL_LEN];
                    resolve_url(base_url, content, resolved, sizeof(resolved));
                    add_og(hi, resolved);
                }
            }
        } else if (!hi->title[0] && tlen >= 6 && strncasecmp(lt, "<title", 6) == 0 && (lt[6] == '>' || isspace((unsigned char)lt[6]))) {
            const char *cl = gt + 1;
            const char *ct = cl;
            while (ct + 7 < end && strncasecmp(ct, "</title", 7) != 0) ct++;
            if (ct > cl) {
                char raw[320];
                size_t k = 0;
                bool ws = false;
                for (const char *q = cl; q < ct && k + 1 < sizeof(raw); q++) {
                    if (isspace((unsigned char)*q)) { if (k > 0 && !ws) { raw[k++] = ' '; ws = true; } }
                    else { raw[k++] = *q; ws = false; }
                }
                while (k > 0 && raw[k - 1] == ' ') k--;
                raw[k] = '\0';
                html_unescape(raw, hi->title, sizeof(hi->title));
            }
        }
        p = gt + 1;
    }
    if (hi->icon_count > 1) qsort(hi->icons, (size_t)hi->icon_count, sizeof(RankedCand), cmp_ranked_desc);
}

/* ---- Minimal escape/depth-aware JSON reader (with \uXXXX UTF-8 unescape) ---- */
static const char *json_skip_ws(const char *p) {
    while (p && (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n')) p++;
    return p;
}

static bool json_hex4(const char *p, unsigned long *out) {
    unsigned long v = 0;
    for (int i = 0; i < 4; i++) {
        unsigned char c = (unsigned char)p[i];
        v <<= 4;
        if (c >= '0' && c <= '9') v |= (unsigned long)(c - '0');
        else if (c >= 'a' && c <= 'f') v |= (unsigned long)(c - 'a' + 10);
        else if (c >= 'A' && c <= 'F') v |= (unsigned long)(c - 'A' + 10);
        else return false;
    }
    *out = v;
    return true;
}

static bool json_parse_str(const char *p, char *out, size_t osz, const char **end_out) {
    if (!p || *p != '"') return false;
    p++;
    size_t j = 0;
    while (*p && *p != '"') {
        if (*p == '\\') {
            p++;
            if (!*p) return false;
            switch (*p) {
                case '"': case '\\': case '/':
                    if (out && j + 1 < osz) out[j++] = *p;
                    p++;
                    break;
                case 'b': if (out && j + 1 < osz) out[j++] = '\b'; p++; break;
                case 'f': if (out && j + 1 < osz) out[j++] = '\f'; p++; break;
                case 'n': if (out && j + 1 < osz) out[j++] = '\n'; p++; break;
                case 'r': if (out && j + 1 < osz) out[j++] = '\r'; p++; break;
                case 't': if (out && j + 1 < osz) out[j++] = '\t'; p++; break;
                case 'u': {
                    unsigned long cp = 0;
                    if (!json_hex4(p + 1, &cp)) return false;
                    p += 5;
                    if (cp >= 0xD800UL && cp <= 0xDBFFUL && p[0] == '\\' && p[1] == 'u') {
                        unsigned long lo = 0;
                        if (json_hex4(p + 2, &lo) && lo >= 0xDC00UL && lo <= 0xDFFFUL) {
                            cp = 0x10000UL + (((cp - 0xD800UL) << 10) | (lo - 0xDC00UL));
                            p += 6;
                        }
                    }
                    if (out && osz > 0) append_utf8(cp, out, osz, &j);
                    break;
                }
                default:
                    if (out && j + 1 < osz) out[j++] = *p;
                    p++;
                    break;
            }
        } else {
            if (out && j + 1 < osz) out[j++] = *p;
            p++;
        }
    }
    if (*p != '"') return false;
    if (out && osz > 0) out[j] = '\0';
    if (end_out) *end_out = p + 1;
    return true;
}

static const char *json_skip_value(const char *p, int depth) {
    if (!p || depth > 64) return NULL;
    p = json_skip_ws(p);
    if (!*p) return NULL;
    if (*p == '"') {
        const char *end = NULL;
        return json_parse_str(p, NULL, 0, &end) ? end : NULL;
    }
    if (*p == '{' || *p == '[') {
        char close_ch = (*p == '{') ? '}' : ']';
        p++;
        for (;;) {
            p = json_skip_ws(p);
            if (!*p) return NULL;
            if (*p == close_ch) return p + 1;
            if (close_ch == '}') {
                if (*p != '"') return NULL;
                const char *ke = NULL;
                if (!json_parse_str(p, NULL, 0, &ke)) return NULL;
                p = json_skip_ws(ke);
                if (*p != ':') return NULL;
                p++;
            }
            p = json_skip_value(p, depth + 1);
            if (!p) return NULL;
            p = json_skip_ws(p);
            if (*p == ',') { p++; continue; }
            if (*p == close_ch) return p + 1;
            return NULL;
        }
    }
    while (*p && *p != ',' && *p != '}' && *p != ']' &&
           *p != ' ' && *p != '\t' && *p != '\r' && *p != '\n') p++;
    return p;
}

static const char *json_find_obj_key(const char *json, const char *key) {
    const char *p = json_skip_ws(json);
    if (!p || *p != '{') return NULL;
    p++;
    char kbuf[128];
    for (;;) {
        p = json_skip_ws(p);
        if (!*p || *p == '}') return NULL;
        if (*p != '"') return NULL;
        const char *ke = NULL;
        if (!json_parse_str(p, kbuf, sizeof(kbuf), &ke)) return NULL;
        p = json_skip_ws(ke);
        if (*p != ':') return NULL;
        p = json_skip_ws(p + 1);
        if (strcmp(kbuf, key) == 0) return p;
        p = json_skip_value(p, 1);
        if (!p) return NULL;
        p = json_skip_ws(p);
        if (*p == ',') { p++; continue; }
        if (*p == '}') return NULL;
        return NULL;
    }
}

/* Object/array-aware manifest icon extractor (skips monochrome, ranks sizes/SVG) */
static void parse_manifest_icons(CURL *curl, const char *manifest_url, HtmlInfo *hi) {
    Buffer b;
    char final_u[MAX_URL_LEN];
    if (!fetch_url(curl, manifest_url, MAX_MANIFEST_BYTES, "application/manifest+json,application/json,*/*;q=0.5", 3, false, &b, final_u, sizeof(final_u))) {
        return;
    }
    const char *p = json_find_obj_key((const char *)b.data, "icons");
    if (p && *p == '[') {
        p++;
        for (;;) {
            p = json_skip_ws(p);
            if (!*p || *p == ']') break;
            if (*p == '{') {
                const char *src_v = json_find_obj_key(p, "src");
                const char *sizes_v = json_find_obj_key(p, "sizes");
                const char *type_v = json_find_obj_key(p, "type");
                const char *purp_v = json_find_obj_key(p, "purpose");

                char src[MAX_URL_LEN] = "", sizes[64] = "", type[64] = "", purp[64] = "";
                if (src_v) (void)json_parse_str(src_v, src, sizeof(src), NULL);
                if (sizes_v) (void)json_parse_str(sizes_v, sizes, sizeof(sizes), NULL);
                if (type_v) (void)json_parse_str(type_v, type, sizeof(type), NULL);
                if (purp_v) (void)json_parse_str(purp_v, purp, sizeof(purp), NULL);

                bool is_mono = purp[0] && ci_contains(purp, strlen(purp), "monochrome") &&
                               !ci_contains(purp, strlen(purp), "any");
                if (!is_mono && src[0]) {
                    char resolved[MAX_URL_LEN];
                    resolve_url(final_u, src, resolved, sizeof(resolved));
                    if (resolved[0]) {
                        int area = parse_sizes_area(sizes);
                        bool is_svg = ci_contains(type, strlen(type), "svg") || ends_with_ci(resolved, ".svg");
                        int score = is_svg ? 920000 : (area >= 64 * 64 ? 880000 + area : 780000 + area);
                        add_ranked_icon(hi, score, resolved);
                    }
                }
            }
            p = json_skip_value(p, 1);
            if (!p) break;
            p = json_skip_ws(p);
            if (*p == ',') { p++; continue; }
            break;
        }
        if (hi->icon_count > 1) qsort(hi->icons, (size_t)hi->icon_count, sizeof(RankedCand), cmp_ranked_desc);
    }
    free(b.data);
}

static bool read_json_str(const char *json, const char *key, char *out, size_t osz) {
    const char *v = json_find_obj_key(json, key);
    if (!v || *v != '"') return false;
    return json_parse_str(v, out, osz, NULL);
}

static bool read_json_bool(const char *json, const char *key) {
    const char *v = json_find_obj_key(json, key);
    return v && strncmp(v, "true", 4) == 0 &&
           (v[4] == '\0' || v[4] == ',' || v[4] == '}' || isspace((unsigned char)v[4]));
}

static long read_json_long(const char *json, const char *key) {
    const char *v = json_find_obj_key(json, key);
    if (!v) return 0;
    return strtol(v, NULL, 10);
}

typedef struct { time_t mtime; size_t size; char path[1280]; } CacheEnt;
static int cmp_cache_asc(const void *a, const void *b) {
    time_t ta = ((const CacheEnt *)a)->mtime, tb = ((const CacheEnt *)b)->mtime;
    return (ta > tb) - (ta < tb);
}

static void prune_cache(const char *dir) {
    DIR *dp = opendir(dir);
    if (!dp) return;
    CacheEnt ents[1024];
    int cnt = 0;
    size_t total = 0;
    time_t now = time(NULL);
    struct dirent *de;
    while ((de = readdir(dp)) != NULL) {
        if (de->d_name[0] == '.') continue;
        char full[1280];
        int n = snprintf(full, sizeof(full), "%s/%s", dir, de->d_name);
        if (n <= 0 || (size_t)n >= sizeof(full)) continue;
        struct stat st;
        if (stat(full, &st) != 0 || !S_ISREG(st.st_mode)) continue;
        if (now - st.st_mtime > CACHE_MAX_AGE_SEC) { unlink(full); continue; }
        if (cnt < 1024) {
            ents[cnt].mtime = st.st_mtime;
            ents[cnt].size = (size_t)st.st_size;
            snprintf(ents[cnt].path, sizeof(ents[cnt].path), "%s", full);
            cnt++;
            total += (size_t)st.st_size;
        }
    }
    closedir(dp);
    if (cnt > CACHE_MAX_FILES || total > CACHE_MAX_BYTES) {
        qsort(ents, (size_t)cnt, sizeof(CacheEnt), cmp_cache_asc);
        for (int i = 0; i < cnt && (cnt - i > CACHE_MAX_FILES || total > CACHE_MAX_BYTES); i++) {
            if (unlink(ents[i].path) == 0) total = total > ents[i].size ? total - ents[i].size : 0;
        }
    }
}

static void emit_result(bool json_mode, bool ok, const char *icon, const char *preview,
                        const char *title, const char *site, bool dark_icon, bool has_alpha, bool cached) {
    if (!json_mode) {
        puts(icon ? icon : "");
        return;
    }
    printf("{\"ok\":%s,\"icon\":", ok ? "true" : "false");
    json_print_escaped(icon ? icon : "");
    fputs(",\"preview\":", stdout);
    json_print_escaped(preview ? preview : "");
    fputs(",\"title\":", stdout);
    json_print_escaped(title ? title : "");
    fputs(",\"site\":", stdout);
    json_print_escaped(site ? site : "");
    printf(",\"darkIcon\":%s,\"hasAlpha\":%s,\"cached\":%s}\n",
           dark_icon ? "true" : "false",
           has_alpha ? "true" : "false",
           cached ? "true" : "false");
}

static void write_dom_meta(const char *path, bool dark_icon, bool has_alpha) {
    char buf[128];
    int n = snprintf(buf, sizeof(buf), "{\"darkIcon\":%s,\"hasAlpha\":%s,\"ts\":%ld}",
                     dark_icon ? "true" : "false", has_alpha ? "true" : "false", (long)time(NULL));
    if (n > 0) (void)atomic_write_bytes(path, (const unsigned char *)buf, (size_t)n);
}

static bool meta_buf_append_escaped(char *buf, size_t bsz, size_t *pos, const char *s, size_t reserve) {
    for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
        size_t need = 1;
        char esc[2] = {0, 0};
        if (*p == '"')       { esc[0] = '\\'; esc[1] = '"';  need = 2; }
        else if (*p == '\\') { esc[0] = '\\'; esc[1] = '\\'; need = 2; }
        else if (*p == '\n') { esc[0] = '\\'; esc[1] = 'n';  need = 2; }
        else if (*p == '\r') { esc[0] = '\\'; esc[1] = 'r';  need = 2; }
        else if (*p == '\t') { esc[0] = '\\'; esc[1] = 't';  need = 2; }
        else if (*p < 0x20)  { continue; }
        else                 { esc[0] = (char)*p; need = 1; }
        if (*pos + need + reserve >= bsz) return false;
        memcpy(buf + *pos, esc, need);
        *pos += need;
    }
    return true;
}

static void write_url_meta(const char *path, bool ok, const char *preview, const char *title, const char *site) {
    char buf[4096];
    size_t pos = 0;
    int head = snprintf(buf, sizeof(buf), "{\"ok\":%s,\"ts\":%ld,\"preview\":\"", ok ? "true" : "false", (long)time(NULL));
    if (head <= 0 || (size_t)head >= sizeof(buf)) return;
    pos = (size_t)head;
    const char *fields[3] = {preview ? preview : "", title ? title : "", site ? site : ""};
    const char *seps[3] = {"\",\"title\":\"", "\",\"site\":\"", "\"}"};
    /* Always reserve enough space for remaining separators + NUL terminator */
    for (int f = 0; f < 3; f++) {
        size_t rem_seps = 0;
        for (int k = f; k < 3; k++) rem_seps += strlen(seps[k]);
        (void)meta_buf_append_escaped(buf, sizeof(buf), &pos, fields[f], rem_seps + 1);
        size_t sl = strlen(seps[f]);
        if (pos + sl < sizeof(buf)) { memcpy(buf + pos, seps[f], sl); pos += sl; }
    }
    buf[pos] = '\0';
    (void)atomic_write_bytes(path, (const unsigned char *)buf, pos);
}

int main(int argc, char **argv) {
    bool json_mode = false;
    const char *raw_url = NULL;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--json") == 0) json_mode = true;
        else if (!raw_url) raw_url = argv[i];
    }

    const char *disabled = getenv("DOTZ_LINK_PREVIEW_DISABLE");
    if ((disabled && strcmp(disabled, "1") == 0) || !raw_url) {
        emit_result(json_mode, false, "", "", "", "", false, false, false);
        return 0;
    }

    char url[MAX_URL_LEN];
    normalize_url(raw_url, url, sizeof(url));
    if (!url[0] || has_sensitive_query(url) || !safe_url(url)) {
        emit_result(json_mode, false, "", "", "", "", false, false, false);
        return 0;
    }

    char scheme[16], host[256];
    int port = 443;
    if (!parse_url_parts(url, scheme, sizeof(scheme), host, sizeof(host), &port)) {
        emit_result(json_mode, false, "", "", "", "", false, false, false);
        return 0;
    }

    if (sodium_init() < 0) return 1;
    curl_global_init(CURL_GLOBAL_DEFAULT);

    const char *xdg_cache = getenv("XDG_CACHE_HOME");
    const char *home = getenv("HOME");
    char cache_dir[1024];
    if (xdg_cache && xdg_cache[0]) snprintf(cache_dir, sizeof(cache_dir), "%s/dotz/link-previews", xdg_cache);
    else snprintf(cache_dir, sizeof(cache_dir), "%s/.cache/dotz/link-previews", home ? home : "");
    (void)mkdir_p_0700(cache_dir);

    char dom_hex[17], url_hex[21];
    sha256_hex_prefix(host, 8, dom_hex);
    sha256_hex_prefix(url, 10, url_hex);

    char icon_path[1200], dom_meta_path[1200], url_meta_path[1200], og_path[1200];
    snprintf(icon_path, sizeof(icon_path), "%s/dom-%s-icon-v4.png", cache_dir, dom_hex);
    snprintf(dom_meta_path, sizeof(dom_meta_path), "%s/dom-%s-v4.json", cache_dir, dom_hex);
    snprintf(url_meta_path, sizeof(url_meta_path), "%s/url-%s-v4.json", cache_dir, url_hex);
    snprintf(og_path, sizeof(og_path), "%s/url-%s-og-v4.jpg", cache_dir, url_hex);

    struct stat st;
    bool icon_exists = (stat(icon_path, &st) == 0 && st.st_size > 32);
    bool dark_icon = false, has_alpha = false;
    size_t dmlen = 0;
    unsigned char *dm = slurp_file(dom_meta_path, 4096, &dmlen);
    if (dm) {
        dark_icon = read_json_bool((const char *)dm, "darkIcon");
        has_alpha = read_json_bool((const char *)dm, "hasAlpha");
        free(dm);
    }

    size_t umlen = 0;
    unsigned char *um = slurp_file(url_meta_path, 8192, &umlen);
    if (um) {
        long ts = read_json_long((const char *)um, "ts");
        bool ok_c = read_json_bool((const char *)um, "ok");
        long age = (long)time(NULL) - ts;
        if (age < (ok_c ? CACHE_MAX_AGE_SEC : NEG_CACHE_TTL) && (icon_exists || !ok_c)) {
            char c_prev[MAX_URL_LEN] = "", c_title[160] = "", c_site[80] = "";
            read_json_str((const char *)um, "preview", c_prev, sizeof(c_prev));
            read_json_str((const char *)um, "title", c_title, sizeof(c_title));
            read_json_str((const char *)um, "site", c_site, sizeof(c_site));
            free(um);
            if (c_prev[0] && stat(c_prev, &st) != 0) c_prev[0] = '\0';
            emit_result(json_mode, icon_exists || c_prev[0], icon_exists ? icon_path : "", c_prev,
                        c_title, c_site, dark_icon, has_alpha, true);
            curl_global_cleanup();
            return 0;
        }
        free(um);
    }

    CURL *curl = curl_easy_init();
    if (!curl) { curl_global_cleanup(); return 1; }

    HtmlInfo hi;
    memset(&hi, 0, sizeof(hi));
    char final_url[MAX_URL_LEN];
    snprintf(final_url, sizeof(final_url), "%s", url);

    Buffer page;
    char saved_og[1200] = "";
    if (fetch_url(curl, url, MAX_HTML_BYTES, "text/html,application/xhtml+xml,image/*,*/*;q=0.7", 4, true, &page, final_url, sizeof(final_url))) {
        if (strncmp(page.ctype, "image/", 6) == 0) {
            if (save_preview_jpg(page.data, page.len, page.ctype, og_path)) snprintf(saved_og, sizeof(saved_og), "%s", og_path);
            if (!icon_exists) {
                Image direct = {0, 0, false, NULL};
                if (decode_square_icon(page.data, page.len, page.ctype, final_url, &direct)) {
                    if (save_icon_png(&direct, icon_path, &has_alpha, &dark_icon)) {
                        icon_exists = true;
                        write_dom_meta(dom_meta_path, dark_icon, has_alpha);
                    }
                    img_free(&direct);
                }
            }
        } else {
            parse_html_info((const char *)page.data, page.len, final_url, &hi);
        }
        free(page.data);
    }

    if (!icon_exists) {
        if (hi.manifest[0]) parse_manifest_icons(curl, hi.manifest, &hi);

        char apex[256];
        apex_domain(host, apex, sizeof(apex));
        const char *hosts[2] = {host, strcmp(apex, host) != 0 ? apex : NULL};

        char fb[MAX_URL_LEN];
        for (int i = 0; i < 2; i++) {
            if (!hosts[i]) continue;
            snprintf(fb, sizeof(fb), "https://%s/apple-touch-icon.png", hosts[i]); add_ranked_icon(&hi, 600000, fb);
            snprintf(fb, sizeof(fb), "https://www.google.com/s2/favicons?sz=128&domain=%s", hosts[i]); add_ranked_icon(&hi, 500000, fb);
            snprintf(fb, sizeof(fb), "https://icons.duckduckgo.com/ip3/%s.ico", hosts[i]); add_ranked_icon(&hi, 480000, fb);
            snprintf(fb, sizeof(fb), "https://icon.horse/icon/%s", hosts[i]); add_ranked_icon(&hi, 460000, fb);
            snprintf(fb, sizeof(fb), "https://%s/favicon.svg", hosts[i]); add_ranked_icon(&hi, 440000, fb);
            snprintf(fb, sizeof(fb), "https://%s/favicon.ico", hosts[i]); add_ranked_icon(&hi, 420000, fb);
        }

        Image best_im = {0, 0, false, NULL};
        int best_score = 0;
        int tries = hi.icon_count < 10 ? hi.icon_count : 10;
        for (int i = 0; i < tries; i++) {
            Buffer ib;
            char fiu[MAX_URL_LEN];
            if (!fetch_url(curl, hi.icons[i].url, MAX_IMG_BYTES,
                           "image/svg+xml,image/webp,image/png,image/x-icon,image/*,*/*;q=0.5",
                           3, false, &ib, fiu, sizeof(fiu))) continue;
            Image cand = {0, 0, false, NULL};
            bool dec = decode_square_icon(ib.data, ib.len, ib.ctype, fiu, &cand);
            free(ib.data);
            if (!dec) continue;

            int side = cand.w > cand.h ? cand.w : cand.h;
            bool is_google_tiny = (strstr(hi.icons[i].url, "google.com/s2/favicons") != NULL && side <= 16);
            int score = is_google_tiny ? 1 : (cand.w * cand.h);
            if (score > best_score) {
                img_free(&best_im);
                best_im = cand;
                best_score = score;
            } else {
                img_free(&cand);
            }
            if (side >= 64 && !is_google_tiny) break;
        }

        if (best_im.rgba) {
            if (save_icon_png(&best_im, icon_path, &has_alpha, &dark_icon)) {
                icon_exists = true;
                write_dom_meta(dom_meta_path, dark_icon, has_alpha);
            }
            img_free(&best_im);
        }
    }

    /* Separately fetch aspect-preserved og:image card */
    if (!saved_og[0] && hi.og_count > 0) {
        if (stat(og_path, &st) == 0 && st.st_size > 256) {
            snprintf(saved_og, sizeof(saved_og), "%s", og_path);
        } else {
            for (int i = 0; i < hi.og_count && i < 3; i++) {
                Buffer ob;
                char fou[MAX_URL_LEN];
                if (!fetch_url(curl, hi.og_images[i], MAX_IMG_BYTES, "image/webp,image/jpeg,image/png,image/*,*/*;q=0.5", 3, false, &ob, fou, sizeof(fou))) continue;
                bool ok_og = save_preview_jpg(ob.data, ob.len, ob.ctype, og_path);
                free(ob.data);
                if (ok_og) { snprintf(saved_og, sizeof(saved_og), "%s", og_path); break; }
            }
        }
    }

    curl_easy_cleanup(curl);
    curl_global_cleanup();

    bool ok_any = icon_exists || saved_og[0] || hi.title[0];
    write_url_meta(url_meta_path, ok_any, saved_og, hi.title, hi.site);
    prune_cache(cache_dir);
    emit_result(json_mode, ok_any, icon_exists ? icon_path : "", saved_og, hi.title, hi.site, dark_icon, has_alpha, false);
    return 0;
}
