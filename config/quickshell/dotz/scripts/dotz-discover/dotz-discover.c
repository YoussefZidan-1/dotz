/*
 * dotz-discover.c — Ultra-fast native C11 discovery, validation & color-schema tool.
 *
 * Replaces Python startup scripts (list-themes.py & list-plugins.py) with a single
 * dependency-free POSIX binary (< 1 ms startup, zero Python interpreter RAM!).
 *
 * Subcommands:
 *   dotz-discover themes <colors_dir> <user_colors_dir> [legacy_builtin] [legacy_user]
 *   dotz-discover plugins <builtin_root> <user_root>
 *   dotz-discover audit-colors <colors_dir>
 *   dotz-discover validate-manifests <builtin_root> [user_root]
 *   dotz-discover audit-isolation <dotz_root>
 *   dotz-discover scaffold <ui|colors|widget|bar-widget> <id> [out_root]
 *   dotz-discover export-state <out.json>
 *   dotz-discover import-state <in.json>
 */
#define _XOPEN_SOURCE 700

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include "../common/dotz_json.h"
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

/* ==========================================================================
 * Minimal string buffer
 * ========================================================================== */
typedef struct {
    char *data;
    size_t len;
    size_t cap;
} Buf;

static void buf_init(Buf *b) {
    b->cap = 256;
    b->len = 0;
    b->data = malloc(b->cap);
    if (b->data) b->data[0] = '\0';
}

static void buf_free(Buf *b) {
    free(b->data);
    b->data = NULL;
    b->len = b->cap = 0;
}

static void buf_reserve(Buf *b, size_t extra) {
    if (!b->data) return;
    if (b->len + extra + 1 <= b->cap) return;
    size_t ncap = b->cap * 2;
    while (ncap < b->len + extra + 1) ncap *= 2;
    char *p = realloc(b->data, ncap);
    if (!p) return;
    b->data = p;
    b->cap = ncap;
}

static void buf_append_n(Buf *b, const char *s, size_t n) {
    buf_reserve(b, n);
    if (!b->data) return;
    memcpy(b->data + b->len, s, n);
    b->len += n;
    b->data[b->len] = '\0';
}

static void buf_append(Buf *b, const char *s) {
    if (s) buf_append_n(b, s, strlen(s));
}

static void buf_json_str(Buf *b, const char *s) {
    buf_append_n(b, "\"", 1);
    if (s) {
        for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
            switch (*p) {
                case '"':  buf_append_n(b, "\\\"", 2); break;
                case '\\': buf_append_n(b, "\\\\", 2); break;
                case '\b': buf_append_n(b, "\\b", 2); break;
                case '\f': buf_append_n(b, "\\f", 2); break;
                case '\n': buf_append_n(b, "\\n", 2); break;
                case '\r': buf_append_n(b, "\\r", 2); break;
                case '\t': buf_append_n(b, "\\t", 2); break;
                default:
                    if (*p < 0x20) {
                        char esc[8];
                        snprintf(esc, sizeof(esc), "\\u%04x", *p);
                        buf_append(b, esc);
                    } else {
                        char c = (char)*p;
                        buf_append_n(b, &c, 1);
                    }
                    break;
            }
        }
    }
    buf_append_n(b, "\"", 1);
}

/* ==========================================================================
 * File helpers
 * ========================================================================== */
static bool is_dir(const char *path) {
    struct stat st;
    return stat(path, &st) == 0 && S_ISDIR(st.st_mode);
}

static bool is_file(const char *path) {
    struct stat st;
    return stat(path, &st) == 0 && S_ISREG(st.st_mode);
}

static char *read_file_all(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    if (sz < 0 || sz > 4 * 1024 * 1024) {
        fclose(f);
        return NULL;
    }
    fseek(f, 0, SEEK_SET);
    char *buf = malloc((size_t)sz + 1);
    if (!buf) {
        fclose(f);
        return NULL;
    }
    size_t rd = fread(buf, 1, (size_t)sz, f);
    fclose(f);
    buf[rd] = '\0';
    if (out_len) *out_len = rd;
    return buf;
}

static int str_cmp_ci(const char *a, const char *b) {
    while (*a && *b) {
        int ca = tolower((unsigned char)*a);
        int cb = tolower((unsigned char)*b);
        if (ca != cb) return ca - cb;
        a++;
        b++;
    }
    return tolower((unsigned char)*a) - tolower((unsigned char)*b);
}

static bool has_json_ext(const char *name) {
    size_t n = strlen(name);
    return n > 5 && strcmp(name + n - 5, ".json") == 0;
}

static bool contains_ci(const char *hay, const char *needle) {
    size_t nh = strlen(hay), nn = strlen(needle);
    if (nn == 0) return true;
    if (nn > nh) return false;
    for (size_t i = 0; i <= nh - nn; i++) {
        size_t j = 0;
        while (j < nn && tolower((unsigned char)hay[i + j]) == tolower((unsigned char)needle[j])) j++;
        if (j == nn) return true;
    }
    return false;
}

static bool path_is_inside(const char *base_dir, const char *candidate_rel, char out_abs[PATH_MAX]) {
    if (!base_dir || !candidate_rel || !*candidate_rel) return false;
    if (candidate_rel[0] == '/') return false;
    char base_real[PATH_MAX];
    if (!realpath(base_dir, base_real)) return false;
    char joined[PATH_MAX];
    int n = snprintf(joined, sizeof(joined), "%s/%s", base_real, candidate_rel);
    if (n < 0 || (size_t)n >= sizeof(joined)) return false;
    char cand_real[PATH_MAX];
    if (!realpath(joined, cand_real)) return false;
    size_t bl = strlen(base_real);
    if (strncmp(cand_real, base_real, bl) != 0) return false;
    if (cand_real[bl] != '/' && cand_real[bl] != '\0') return false;
    if (!is_file(cand_real)) return false;
    snprintf(out_abs, PATH_MAX, "%s", cand_real);
    return true;
}

/* ==========================================================================
 * Strict depth-aware JSON value navigator (zero external deps!)
 * ========================================================================== */
static const char *skip_ws(const char *p) {
    while (*p && (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n')) p++;
    return p;
}

static const char *skip_json_str(const char *p) {
    if (*p != '"') return p;
    p++;
    while (*p) {
        if (*p == '\\' && p[1]) { p += 2; continue; }
        if (*p == '"') return p + 1;
        p++;
    }
    return p;
}

static const char *skip_json_val(const char *p) {
    p = skip_ws(p);
    if (!*p) return p;
    if (*p == '"') return skip_json_str(p);
    if (*p == '{' || *p == '[') {
        char open = *p, close = (open == '{') ? '}' : ']';
        int depth = 1;
        p++;
        while (*p && depth > 0) {
            if (*p == '"') { p = skip_json_str(p); continue; }
            if (*p == open) depth++;
            else if (*p == close) depth--;
            p++;
        }
        return p;
    }
    while (*p && *p != ',' && *p != '}' && *p != ']' && !isspace((unsigned char)*p)) p++;
    return p;
}

/* Returns pointer to the value of top-level `key` inside object `obj`, or NULL. */
static const char *json_find_key(const char *obj, const char *key) {
    if (!obj) return NULL;
    const char *p = skip_ws(obj);
    if (*p != '{') return NULL;
    p++;
    size_t klen = strlen(key);
    while (*p) {
        p = skip_ws(p);
        if (*p == '}') return NULL;
        if (*p == ',') { p++; continue; }
        if (*p != '"') return NULL;
        const char *kstart = p + 1;
        const char *kend = skip_json_str(p);
        if (kend <= kstart) return NULL;
        size_t len = (size_t)(kend - kstart - 1);
        p = skip_ws(kend);
        if (*p != ':') return NULL;
        p = skip_ws(p + 1);
        if (len == klen && strncmp(kstart, key, klen) == 0) {
            return p;
        }
        p = skip_json_val(p);
    }
    return NULL;
}

static int hex4_val(const char *p) {
    int v = 0;
    for (int i = 0; i < 4; i++) {
        unsigned char c = (unsigned char)p[i];
        int d;
        if (c >= '0' && c <= '9') d = c - '0';
        else if (c >= 'a' && c <= 'f') d = c - 'a' + 10;
        else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
        else return -1;
        v = (v << 4) | d;
    }
    return v;
}

static size_t append_utf8(unsigned int cp, char *out, size_t i, size_t cap) {
    if (cp < 0x80) {
        if (i + 1 < cap) out[i++] = (char)cp;
    } else if (cp < 0x800) {
        if (i + 2 < cap) {
            out[i++] = (char)(0xC0 | (cp >> 6));
            out[i++] = (char)(0x80 | (cp & 0x3F));
        }
    } else if (cp < 0x10000) {
        if (i + 3 < cap) {
            out[i++] = (char)(0xE0 | (cp >> 12));
            out[i++] = (char)(0x80 | ((cp >> 6) & 0x3F));
            out[i++] = (char)(0x80 | (cp & 0x3F));
        }
    } else if (cp <= 0x10FFFF) {
        if (i + 4 < cap) {
            out[i++] = (char)(0xF0 | (cp >> 18));
            out[i++] = (char)(0x80 | ((cp >> 12) & 0x3F));
            out[i++] = (char)(0x80 | ((cp >> 6) & 0x3F));
            out[i++] = (char)(0x80 | (cp & 0x3F));
        }
    }
    return i;
}

static bool json_parse_str(const char *val, char *out, size_t cap) {
    if (!val || cap == 0) return false;
    val = skip_ws(val);
    if (*val != '"') return false;
    val++;
    size_t i = 0;
    while (*val && *val != '"') {
        if (*val == '\\' && val[1]) {
            val++;
            char c = *val;
            if (c == 'n') { if (i + 1 < cap) out[i++] = '\n'; val++; }
            else if (c == 'r') { if (i + 1 < cap) out[i++] = '\r'; val++; }
            else if (c == 't') { if (i + 1 < cap) out[i++] = '\t'; val++; }
            else if (c == 'b') { if (i + 1 < cap) out[i++] = '\b'; val++; }
            else if (c == 'f') { if (i + 1 < cap) out[i++] = '\f'; val++; }
            else if (c == 'u' && val[1] && val[2] && val[3] && val[4]) {
                int cp = hex4_val(val + 1);
                if (cp < 0) return false;
                val += 5;
                if (cp >= 0xD800 && cp <= 0xDBFF) {
                    if (val[0] == '\\' && val[1] == 'u' && val[2] && val[3] && val[4] && val[5]) {
                        int low = hex4_val(val + 2);
                        if (low >= 0xDC00 && low <= 0xDFFF) {
                            unsigned int full = 0x10000U + (((unsigned int)(cp - 0xD800) << 10) | (unsigned int)(low - 0xDC00));
                            i = append_utf8(full, out, i, cap);
                            val += 6;
                            continue;
                        }
                    }
                    i = append_utf8(0xFFFD, out, i, cap);
                } else {
                    i = append_utf8((unsigned int)cp, out, i, cap);
                }
            } else {
                if (i + 1 < cap) out[i++] = c;
                val++;
            }
        } else {
            if (i + 1 < cap) out[i++] = *val;
            val++;
        }
    }
    out[i] = '\0';
    return *val == '"';
}

static bool json_get_str(const char *obj, const char *key, char *out, size_t cap) {
    const char *v = json_find_key(obj, key);
    return v ? json_parse_str(v, out, cap) : false;
}

static bool json_get_raw(const char *obj, const char *key, Buf *out) {
    const char *v = json_find_key(obj, key);
    if (!v) return false;
    const char *end = skip_json_val(v);
    if (end <= v) return false;
    buf_append_n(out, v, (size_t)(end - v));
    return true;
}

static bool json_get_int(const char *obj, const char *key, int *out) {
    const char *v = json_find_key(obj, key);
    if (!v) return false;
    v = skip_ws(v);
    if (*v != '-' && !isdigit((unsigned char)*v)) return false;
    char *end = NULL;
    long n = strtol(v, &end, 10);
    if (end == v) return false;
    *out = (int)n;
    return true;
}

/* ==========================================================================
 * WCAG 2.1 Color Math
 * ========================================================================== */
static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static bool parse_hex_rgb(const char *hex, int *r, int *g, int *b) {
    if (!hex) return false;
    if (*hex == '#') hex++;
    size_t n = strlen(hex);
    if (n == 3) {
        int r0 = hex_val(hex[0]), g0 = hex_val(hex[1]), b0 = hex_val(hex[2]);
        if (r0 < 0 || g0 < 0 || b0 < 0) return false;
        *r = r0 * 17; *g = g0 * 17; *b = b0 * 17;
        return true;
    }
    if (n == 6 || n == 8) {
        if (n == 8) hex += 2;
        int r1 = hex_val(hex[0]), r2 = hex_val(hex[1]);
        int g1 = hex_val(hex[2]), g2 = hex_val(hex[3]);
        int b1 = hex_val(hex[4]), b2 = hex_val(hex[5]);
        if (r1 < 0 || r2 < 0 || g1 < 0 || g2 < 0 || b1 < 0 || b2 < 0) return false;
        *r = r1 * 16 + r2; *g = g1 * 16 + g2; *b = b1 * 16 + b2;
        return true;
    }
    return false;
}

static double srgb_lin(int c) {
    double v = (double)c / 255.0;
    return (v <= 0.03928) ? (v / 12.92) : pow((v + 0.055) / 1.055, 2.4);
}

static double wcag_lum(const char *hex) {
    int r = 0, g = 0, b = 0;
    if (!parse_hex_rgb(hex, &r, &g, &b)) return 0.0;
    return 0.2126 * srgb_lin(r) + 0.7152 * srgb_lin(g) + 0.0722 * srgb_lin(b);
}

static double wcag_contrast(const char *a, const char *b) {
    double la = wcag_lum(a), lb = wcag_lum(b);
    double hi = (la > lb) ? la : lb;
    double lo = (la > lb) ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
}

static void pick_col_alias(const char *cols, const char *v2, const char *v1, const char *fb, char out[32]) {
    if (cols && json_get_str(cols, v2, out, 32) && out[0]) return;
    if (cols && v1 && json_get_str(cols, v1, out, 32) && out[0]) return;
    snprintf(out, 32, "%s", fb);
}

/* ==========================================================================
 * Theme Discovery (`themes`)
 * ========================================================================== */
typedef struct {
    char id[128];
    char name[128];
    char kind[16];
    char desc[256];
    char source[32];
    char path[PATH_MAX];
    char bg[32], surface[32], accent[32], secondary[32], danger[32], info[32], text_on_bg[32];
    int schema;
} ThemeEntry;

typedef struct {
    ThemeEntry *items;
    size_t len;
    size_t cap;
} ThemeVec;

static void tv_push_or_replace(ThemeVec *v, const ThemeEntry *e) {
    for (size_t i = 0; i < v->len; i++) {
        if (strcmp(v->items[i].id, e->id) == 0) {
            v->items[i] = *e;
            return;
        }
    }
    if (v->len == v->cap) {
        size_t ncap = v->cap ? v->cap * 2 : 32;
        ThemeEntry *p = realloc(v->items, ncap * sizeof(ThemeEntry));
        if (!p) return;
        v->items = p;
        v->cap = ncap;
    }
    v->items[v->len++] = *e;
}

static int cmp_theme(const void *a, const void *b) {
    const ThemeEntry *ta = (const ThemeEntry *)a;
    const ThemeEntry *tb = (const ThemeEntry *)b;
    return str_cmp_ci(ta->name, tb->name);
}

static bool load_theme_file(const char *path, const char *id, const char *source, ThemeEntry *out) {
    size_t len = 0;
    char *raw = read_file_all(path, &len);
    if (!raw) return false;
    const char *root = skip_ws(raw);
    if (*root != '{') { free(raw); return false; }

    memset(out, 0, sizeof(*out));
    snprintf(out->id, sizeof(out->id), "%s", id);
    snprintf(out->source, sizeof(out->source), "%s", source);
    snprintf(out->path, sizeof(out->path), "%s", path);

    if (!json_get_str(root, "name", out->name, sizeof(out->name)) || !out->name[0]) {
        snprintf(out->name, sizeof(out->name), "%s", id);
    }
    if (!json_get_str(root, "description", out->desc, sizeof(out->desc))) {
        if (!json_get_str(root, "desc", out->desc, sizeof(out->desc))) {
            snprintf(out->desc, sizeof(out->desc), "%s palette", source);
        }
    }
    out->schema = 1;
    json_get_int(root, "schema", &out->schema);

    const char *cols = json_find_key(root, "colors");
    if (!cols || *skip_ws(cols) != '{') cols = root;

    pick_col_alias(cols, "bg", "canvas", "#161D3A", out->bg);
    pick_col_alias(cols, "surface", "surfaceDark", out->bg, out->surface);
    pick_col_alias(cols, "accent", "blue", "#2149C9", out->accent);
    pick_col_alias(cols, "secondary", "gold", "#EBC846", out->secondary);
    pick_col_alias(cols, "danger", "red", "#D93E32", out->danger);
    pick_col_alias(cols, "info", "cyan", "#48CBF2", out->info);
    pick_col_alias(cols, "textOnBg", "textOnCanvas", "#F4F7FC", out->text_on_bg);
    if (!json_find_key(cols, "textOnBg") && !json_find_key(cols, "textOnCanvas")) {
        pick_col_alias(cols, "text", "white", "#F4F7FC", out->text_on_bg);
    }

    char kbuf[16] = {0};
    if (json_get_str(root, "kind", kbuf, sizeof(kbuf)) &&
        (strcmp(kbuf, "dark") == 0 || strcmp(kbuf, "light") == 0)) {
        snprintf(out->kind, sizeof(out->kind), "%s", kbuf);
    } else if (contains_ci(out->name, "light") || contains_ci(out->name, "latte") || contains_ci(out->name, "day")) {
        snprintf(out->kind, sizeof(out->kind), "light");
    } else {
        snprintf(out->kind, sizeof(out->kind), "%s", wcag_lum(out->surface) >= 0.179 ? "light" : "dark");
    }

    free(raw);
    return true;
}

static void scan_theme_dir(ThemeVec *vec, const char *dir, const char *source) {
    if (!dir || !*dir || !is_dir(dir)) return;
    DIR *dp = opendir(dir);
    if (!dp) return;
    struct dirent *de;
    while ((de = readdir(dp)) != NULL) {
        if (de->d_name[0] == '.' || !has_json_ext(de->d_name)) continue;
        char full[PATH_MAX];
        int n = snprintf(full, sizeof(full), "%s/%s", dir, de->d_name);
        if (n < 0 || (size_t)n >= sizeof(full) || !is_file(full)) continue;
        char tid[128];
        size_t idlen = strlen(de->d_name) - 5;
        if (idlen >= sizeof(tid)) idlen = sizeof(tid) - 1;
        memcpy(tid, de->d_name, idlen);
        tid[idlen] = '\0';
        ThemeEntry e;
        if (load_theme_file(full, tid, source, &e)) {
            tv_push_or_replace(vec, &e);
        }
    }
    closedir(dp);
}

static int cmd_themes(int argc, char **argv) {
    ThemeVec vec = {0};
    const char *colors_dir = (argc > 2) ? argv[2] : "";
    const char *user_colors_dir = (argc > 3) ? argv[3] : "";
    const char *legacy_builtin = (argc > 4) ? argv[4] : "";
    const char *legacy_user = (argc > 5) ? argv[5] : "";

    /* Legacy dirs load first so pure v2 colors/ override them cleanly. */
    scan_theme_dir(&vec, legacy_builtin, "legacy");
    scan_theme_dir(&vec, colors_dir, "builtin");
    scan_theme_dir(&vec, legacy_user, "user-legacy");
    scan_theme_dir(&vec, user_colors_dir, "user");

    if (vec.len > 1) qsort(vec.items, vec.len, sizeof(ThemeEntry), cmp_theme);

    Buf out;
    buf_init(&out);
    buf_append(&out, "[");
    for (size_t i = 0; i < vec.len; i++) {
        const ThemeEntry *e = &vec.items[i];
        if (i > 0) buf_append(&out, ",");
        buf_append(&out, "{\"id\":"); buf_json_str(&out, e->id);
        buf_append(&out, ",\"name\":"); buf_json_str(&out, e->name);
        buf_append(&out, ",\"kind\":"); buf_json_str(&out, e->kind);
        buf_append(&out, ",\"desc\":"); buf_json_str(&out, e->desc);
        buf_append(&out, ",\"source\":"); buf_json_str(&out, e->source);
        buf_append(&out, ",\"path\":"); buf_json_str(&out, e->path);
        char sbuf[16];
        snprintf(sbuf, sizeof(sbuf), "%d", e->schema);
        buf_append(&out, ",\"schema\":"); buf_append(&out, sbuf);
        buf_append(&out, ",\"c\":"); buf_json_str(&out, e->bg);
        buf_append(&out, ",\"s\":"); buf_json_str(&out, e->surface);
        buf_append(&out, ",\"b\":"); buf_json_str(&out, e->accent);
        buf_append(&out, ",\"g\":"); buf_json_str(&out, e->secondary);
        buf_append(&out, ",\"a\":"); buf_json_str(&out, e->danger);
        buf_append(&out, ",\"y\":"); buf_json_str(&out, e->info);
        buf_append(&out, ",\"t\":"); buf_json_str(&out, e->text_on_bg);
        buf_append(&out, "}");
    }
    buf_append(&out, "]\n");
    fputs(out.data ? out.data : "[]\n", stdout);
    buf_free(&out);
    free(vec.items);
    return 0;
}

/* ==========================================================================
 * Plugin Discovery (`plugins`) — Zero hardcoded plugin priority or sorting!
 * ========================================================================== */
typedef struct {
    char id[128];
    char name[128];
    char *json_blob;
} PluginEntry;

typedef struct {
    PluginEntry *items;
    size_t len;
    size_t cap;
} PluginVec;

#define DOTZ_API_MIN 1
#define DOTZ_API_MAX 2

static bool pv_has_id(const PluginVec *v, const char *id) {
    for (size_t i = 0; i < v->len; i++) {
        if (strcmp(v->items[i].id, id) == 0) return true;
    }
    return false;
}

static void emit_sanitized_path_map(Buf *out, const char *obj, const char *map_key,
                                    const char *pdir, const char *pid,
                                    Buf *out_errs, int *err_count) {
    const char *m = json_find_key(obj, map_key);
    if (!m || *skip_ws(m) != '{') {
        buf_append(out, "{}");
        return;
    }
    const char *p = skip_ws(m) + 1;
    buf_append(out, "{");
    bool first = true;
    while (*p) {
        p = skip_ws(p);
        if (*p == '}') break;
        if (*p == ',') { p++; continue; }
        if (*p != '"') break;
        char kname[128] = {0};
        if (!json_parse_str(p, kname, sizeof(kname))) break;
        p = skip_ws(skip_json_str(p));
        if (*p != ':') break;
        p = skip_ws(p + 1);
        char rel[256] = {0};
        if (json_parse_str(p, rel, sizeof(rel)) && rel[0]) {
            char abs_buf[PATH_MAX];
            if (path_is_inside(pdir, rel, abs_buf)) {
                if (!first) buf_append(out, ",");
                first = false;
                buf_json_str(out, kname);
                buf_append(out, ":");
                buf_json_str(out, rel);
            } else {
                if (*err_count > 0) buf_append(out_errs, ",");
                char msg[512];
                snprintf(msg, sizeof(msg), "%s: %s.%s path '%s' missing or escapes plugin dir", pid, map_key, kname, rel);
                buf_json_str(out_errs, msg);
                (*err_count)++;
            }
        }
        p = skip_json_val(p);
    }
    buf_append(out, "}");
}

static void pv_push_or_replace(PluginVec *v, const PluginEntry *e) {
    for (size_t i = 0; i < v->len; i++) {
        if (strcmp(v->items[i].id, e->id) == 0) {
            free(v->items[i].json_blob);
            v->items[i] = *e;
            return;
        }
    }
    if (v->len == v->cap) {
        size_t ncap = v->cap ? v->cap * 2 : 16;
        PluginEntry *p = realloc(v->items, ncap * sizeof(PluginEntry));
        if (!p) { free(e->json_blob); return; }
        v->items = p;
        v->cap = ncap;
    }
    v->items[v->len++] = *e;
}

static int cmp_plugin(const void *a, const void *b) {
    const PluginEntry *pa = (const PluginEntry *)a;
    const PluginEntry *pb = (const PluginEntry *)b;
    return str_cmp_ci(pa->name, pb->name);
}

static void append_raw_or(Buf *b, const char *obj, const char *key, const char *fallback) {
    Buf tmp;
    buf_init(&tmp);
    if (json_get_raw(obj, key, &tmp) && tmp.len > 0) {
        buf_append_n(b, tmp.data, tmp.len);
    } else {
        buf_append(b, fallback);
    }
    buf_free(&tmp);
}

static void scan_plugin_kind(const char *builtin_root, const char *user_root, const char *kind, Buf *out_arr, Buf *out_errs, int *err_count) {
    PluginVec vec = {0};
    const char *sources[2] = { "builtin", "user" };
    const char *roots[2] = { builtin_root, user_root };

    for (int s = 0; s < 2; s++) {
        if (!roots[s] || !*roots[s]) continue;
        char kdir[PATH_MAX];
        int n = snprintf(kdir, sizeof(kdir), "%s/%s", roots[s], kind);
        if (n < 0 || (size_t)n >= sizeof(kdir) || !is_dir(kdir)) continue;

        DIR *dp = opendir(kdir);
        if (!dp) continue;
        struct dirent *de;
        while ((de = readdir(dp)) != NULL) {
            if (de->d_name[0] == '.') continue;
            char pdir[PATH_MAX], mpath[PATH_MAX];
            int np = snprintf(pdir, sizeof(pdir), "%s/%s", kdir, de->d_name);
            if (np < 0 || (size_t)np >= sizeof(pdir)) continue;
            int nm = snprintf(mpath, sizeof(mpath), "%s/manifest.json", pdir);
            if (nm < 0 || (size_t)nm >= sizeof(mpath)) continue;
            if (!is_dir(pdir) || !is_file(mpath)) continue;

            size_t mlen = 0;
            char *raw = read_file_all(mpath, &mlen);
            if (!raw) continue;
            const char *root = skip_ws(raw);
            if (*root != '{') {
                if (*err_count > 0) buf_append(out_errs, ",");
                buf_json_str(out_errs, mpath);
                (*err_count)++;
                free(raw);
                continue;
            }

            char id[128] = {0}, name[128] = {0}, version[32] = {0}, author[64] = {0};
            char desc[512] = {0}, status[32] = {0}, bar_pos[32] = {0};
            char entry_rel[256] = {0}, rec_theme[128] = {0}, legacy_theme[256] = {0};
            char entry_abs[PATH_MAX] = {0}, theme_abs[PATH_MAX] = {0};
            char accent_tok[64] = {0}, short_lbl[64] = {0}, prefix[64] = {0};
            int api_ver = 1, reserve_h = -1;
            bool has_reserve = json_get_int(root, "reserveHeight", &reserve_h);

            if (!json_get_str(root, "id", id, sizeof(id)) || !id[0]) snprintf(id, sizeof(id), "%.127s", de->d_name);
            if (!json_get_str(root, "name", name, sizeof(name)) || !name[0]) snprintf(name, sizeof(name), "%s", id);
            if (!json_get_str(root, "version", version, sizeof(version))) snprintf(version, sizeof(version), "1.0.0");
            if (!json_get_str(root, "author", author, sizeof(author))) snprintf(author, sizeof(author), "community");
            json_get_str(root, "description", desc, sizeof(desc));
            if (!json_get_str(root, "status", status, sizeof(status))) snprintf(status, sizeof(status), "stable");
            if (!json_get_str(root, "barPosition", bar_pos, sizeof(bar_pos))) snprintf(bar_pos, sizeof(bar_pos), "top");
            json_get_int(root, "apiVersion", &api_ver);
            json_get_str(root, "recommendedColorTheme", rec_theme, sizeof(rec_theme));
            json_get_str(root, "accentToken", accent_tok, sizeof(accent_tok));
            json_get_str(root, "shortLabel", short_lbl, sizeof(short_lbl));
            json_get_str(root, "prefix", prefix, sizeof(prefix));

            if (json_get_str(root, "entry", entry_rel, sizeof(entry_rel)) && entry_rel[0]) {
                if (!path_is_inside(pdir, entry_rel, entry_abs)) {
                    /* Reject path traversal or missing entry explicitly */
                    entry_abs[0] = '\0';
                    if (*err_count > 0) buf_append(out_errs, ",");
                    char msg[512];
                    snprintf(msg, sizeof(msg), "%s: invalid or missing entry '%s'", id, entry_rel);
                    buf_json_str(out_errs, msg);
                    (*err_count)++;
                }
            }
            if (json_get_str(root, "theme", legacy_theme, sizeof(legacy_theme)) && legacy_theme[0]) {
                if (!path_is_inside(pdir, legacy_theme, theme_abs)) {
                    theme_abs[0] = '\0';
                    if (*err_count > 0) buf_append(out_errs, ",");
                    char msg[512];
                    snprintf(msg, sizeof(msg), "%s: theme '%s' missing or escapes plugin dir", id, legacy_theme);
                    buf_json_str(out_errs, msg);
                    (*err_count)++;
                }
            }

            bool overrides = (s == 1 && pv_has_id(&vec, id));
            bool compatible = (api_ver >= DOTZ_API_MIN && api_ver <= DOTZ_API_MAX);
            if (!compatible) {
                if (*err_count > 0) buf_append(out_errs, ",");
                char msg[512];
                snprintf(msg, sizeof(msg), "%s: unsupported apiVersion %d (supported %d..%d)", id, api_ver, DOTZ_API_MIN, DOTZ_API_MAX);
                buf_json_str(out_errs, msg);
                (*err_count)++;
            }

            Buf eb;
            buf_init(&eb);
            buf_append(&eb, "{\"id\":"); buf_json_str(&eb, id);
            buf_append(&eb, ",\"kind\":"); buf_json_str(&eb, kind);
            buf_append(&eb, ",\"name\":"); buf_json_str(&eb, name);
            buf_append(&eb, ",\"version\":"); buf_json_str(&eb, version);
            buf_append(&eb, ",\"author\":"); buf_json_str(&eb, author);
            buf_append(&eb, ",\"status\":"); buf_json_str(&eb, status);
            buf_append(&eb, ",\"description\":"); buf_json_str(&eb, desc);
            buf_append(&eb, ",\"barPosition\":"); buf_json_str(&eb, bar_pos);
            buf_append(&eb, ",\"recommendedColorTheme\":"); buf_json_str(&eb, rec_theme);
            char abuf[32];
            snprintf(abuf, sizeof(abuf), "%d", api_ver);
            buf_append(&eb, ",\"apiVersion\":"); buf_append(&eb, abuf);
            buf_append(&eb, ",\"compatible\":"); buf_append(&eb, compatible ? "true" : "false");
            buf_append(&eb, ",\"overrides\":"); buf_append(&eb, overrides ? "true" : "false");
            buf_append(&eb, ",\"reserveHeight\":");
            if (has_reserve) { snprintf(abuf, sizeof(abuf), "%d", reserve_h); buf_append(&eb, abuf); }
            else buf_append(&eb, "null");
            buf_append(&eb, ",\"ownsReserveZone\":"); append_raw_or(&eb, root, "ownsReserveZone", "false");
            buf_append(&eb, ",\"source\":"); buf_json_str(&eb, sources[s]);
            buf_append(&eb, ",\"dir\":"); buf_json_str(&eb, pdir);
            buf_append(&eb, ",\"entry\":"); buf_json_str(&eb, entry_abs);
            buf_append(&eb, ",\"theme\":"); buf_json_str(&eb, theme_abs);
            buf_append(&eb, ",\"accentToken\":"); buf_json_str(&eb, accent_tok);
            buf_append(&eb, ",\"shortLabel\":"); buf_json_str(&eb, short_lbl);
            buf_append(&eb, ",\"prefix\":"); buf_json_str(&eb, prefix);
            buf_append(&eb, ",\"preview\":"); append_raw_or(&eb, root, "preview", "{}");
            buf_append(&eb, ",\"capabilities\":"); append_raw_or(&eb, root, "capabilities", "{}");
            buf_append(&eb, ",\"inspectorSections\":"); append_raw_or(&eb, root, "inspectorSections", "[]");
            buf_append(&eb, ",\"schema\":"); append_raw_or(&eb, root, "schema", "[]");
            buf_append(&eb, ",\"defaults\":"); append_raw_or(&eb, root, "defaults", "{}");
            buf_append(&eb, ",\"settings\":"); append_raw_or(&eb, root, "settings", "[]");
            buf_append(&eb, ",\"layout\":"); append_raw_or(&eb, root, "layout", "{}");
            buf_append(&eb, ",\"barStyle\":"); append_raw_or(&eb, root, "barStyle", "{}");
            buf_append(&eb, ",\"surface\":"); append_raw_or(&eb, root, "surface", "{}");
            buf_append(&eb, ",\"chrome\":"); append_raw_or(&eb, root, "chrome", "{}");
            buf_append(&eb, ",\"kit\":"); emit_sanitized_path_map(&eb, root, "kit", pdir, id, out_errs, err_count);
            buf_append(&eb, ",\"surfaces\":"); emit_sanitized_path_map(&eb, root, "surfaces", pdir, id, out_errs, err_count);
            buf_append(&eb, ",\"fonts\":"); append_raw_or(&eb, root, "fonts", "{}");
            buf_append(&eb, ",\"fontFiles\":"); emit_sanitized_path_map(&eb, root, "fontFiles", pdir, id, out_errs, err_count);
            buf_append(&eb, "}");

            PluginEntry pe;
            memset(&pe, 0, sizeof(pe));
            snprintf(pe.id, sizeof(pe.id), "%s", id);
            snprintf(pe.name, sizeof(pe.name), "%s", name);
            if (eb.data) {
                pe.json_blob = eb.data;
                eb.data = NULL;
                eb.len = eb.cap = 0;
                pv_push_or_replace(&vec, &pe);
            }
            buf_free(&eb);
            free(raw);
        }
        closedir(dp);
    }

    if (vec.len > 1) qsort(vec.items, vec.len, sizeof(PluginEntry), cmp_plugin);
    for (size_t i = 0; i < vec.len; i++) {
        if (i > 0) buf_append(out_arr, ",");
        if (vec.items[i].json_blob) buf_append(out_arr, vec.items[i].json_blob);
        free(vec.items[i].json_blob);
    }
    free(vec.items);
}

static int cmd_plugins(int argc, char **argv) {
    const char *builtin_root = (argc > 2) ? argv[2] : "";
    const char *user_root = (argc > 3) ? argv[3] : "";
    Buf out, errs;
    buf_init(&out);
    buf_init(&errs);
    int err_count = 0;

    buf_append(&out, "{\"ui\":[");
    scan_plugin_kind(builtin_root, user_root, "ui", &out, &errs, &err_count);
    buf_append(&out, "],\"colors\":[");
    scan_plugin_kind(builtin_root, user_root, "colors", &out, &errs, &err_count);
    buf_append(&out, "],\"widgets\":[");
    scan_plugin_kind(builtin_root, user_root, "widgets", &out, &errs, &err_count);
    buf_append(&out, "],\"errors\":[");
    if (errs.data) buf_append(&out, errs.data);
    buf_append(&out, "]}\n");

    fputs(out.data ? out.data : "{\"ui\":[],\"colors\":[],\"widgets\":[],\"errors\":[]}\n", stdout);
    buf_free(&out);
    buf_free(&errs);
    return 0;
}

/* ==========================================================================
 * Pure Color Theme Schema v2 + WCAG 2.1 Contrast Gate (`audit-colors`)
 * ========================================================================== */
static int cmd_audit_colors(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "Usage: dotz-discover audit-colors <colors_dir>\n");
        return 2;
    }
    const char *dir = argv[2];
    if (!is_dir(dir)) {
        fprintf(stderr, "Not a directory: %s\n", dir);
        return 2;
    }

    static const char *forbidden[] = { "chrome", "fonts", "shape", "motion", "fx", "barPosition", "layout", NULL };
    DIR *dp = opendir(dir);
    if (!dp) return 2;

    int total = 0, failures = 0;
    struct dirent *de;
    while ((de = readdir(dp)) != NULL) {
        if (de->d_name[0] == '.' || !has_json_ext(de->d_name)) continue;
        char full[PATH_MAX];
        snprintf(full, sizeof(full), "%s/%s", dir, de->d_name);
        if (!is_file(full)) continue;
        total++;

        size_t len = 0;
        char *raw = read_file_all(full, &len);
        if (!raw) {
            fprintf(stderr, "FAIL %s: unreadable\n", de->d_name);
            failures++;
            continue;
        }
        const char *root = skip_ws(raw);
        if (*root != '{') {
            fprintf(stderr, "FAIL %s: invalid JSON root\n", de->d_name);
            failures++;
            free(raw);
            continue;
        }

        int schema = 0;
        if (!json_get_int(root, "schema", &schema) || schema != 2) {
            fprintf(stderr, "FAIL %s: expected schema == 2\n", de->d_name);
            failures++;
        }

        for (int i = 0; forbidden[i]; i++) {
            if (json_find_key(root, forbidden[i])) {
                fprintf(stderr, "FAIL %s: forbidden non-color key '%s'\n", de->d_name, forbidden[i]);
                failures++;
            }
        }

        const char *cols = json_find_key(root, "colors");
        if (!cols || *skip_ws(cols) != '{') {
            fprintf(stderr, "FAIL %s: missing colors object\n", de->d_name);
            failures++;
            free(raw);
            continue;
        }

        char bg[32] = {0}, surface[32] = {0}, text[32] = {0}, text_on_bg[32] = {0}, text_sub[32] = {0}, accent[32] = {0};
        if (!json_get_str(cols, "bg", bg, sizeof(bg)) || !bg[0]) {
            fprintf(stderr, "FAIL %s: missing colors.bg\n", de->d_name);
            failures++;
        }
        if (!json_get_str(cols, "surface", surface, sizeof(surface)) || !surface[0]) {
            snprintf(surface, sizeof(surface), "%s", bg);
        }
        if (!json_get_str(cols, "text", text, sizeof(text)) || !text[0]) {
            fprintf(stderr, "FAIL %s: missing colors.text\n", de->d_name);
            failures++;
        }
        if (!json_get_str(cols, "textOnBg", text_on_bg, sizeof(text_on_bg)) || !text_on_bg[0]) {
            snprintf(text_on_bg, sizeof(text_on_bg), "%s", text);
        }
        if (!json_get_str(cols, "accent", accent, sizeof(accent)) || !accent[0]) {
            fprintf(stderr, "FAIL %s: missing colors.accent\n", de->d_name);
            failures++;
        }
        json_get_str(cols, "textSub", text_sub, sizeof(text_sub));

        int tr, tg, tb;
        bool hex_ok = true;
        if (bg[0] && !parse_hex_rgb(bg, &tr, &tg, &tb)) { fprintf(stderr, "FAIL %s: invalid hex colors.bg '%s'\n", de->d_name, bg); failures++; hex_ok = false; }
        if (surface[0] && !parse_hex_rgb(surface, &tr, &tg, &tb)) { fprintf(stderr, "FAIL %s: invalid hex colors.surface '%s'\n", de->d_name, surface); failures++; hex_ok = false; }
        if (text[0] && !parse_hex_rgb(text, &tr, &tg, &tb)) { fprintf(stderr, "FAIL %s: invalid hex colors.text '%s'\n", de->d_name, text); failures++; hex_ok = false; }
        if (text_on_bg[0] && !parse_hex_rgb(text_on_bg, &tr, &tg, &tb)) { fprintf(stderr, "FAIL %s: invalid hex colors.textOnBg '%s'\n", de->d_name, text_on_bg); failures++; hex_ok = false; }
        if (accent[0] && !parse_hex_rgb(accent, &tr, &tg, &tb)) { fprintf(stderr, "FAIL %s: invalid hex colors.accent '%s'\n", de->d_name, accent); failures++; hex_ok = false; }
        if (text_sub[0] && !parse_hex_rgb(text_sub, &tr, &tg, &tb)) { fprintf(stderr, "FAIL %s: invalid hex colors.textSub '%s'\n", de->d_name, text_sub); failures++; hex_ok = false; }
        if (!hex_ok || !bg[0] || !text[0] || !accent[0]) { free(raw); continue; }

        double cr_surf = wcag_contrast(text, surface);
        double cr_bg = wcag_contrast(text_on_bg, bg);
        double cr_acc_w = wcag_contrast("#FFFFFF", accent);
        double cr_acc_b = wcag_contrast("#000000", accent);
        double cr_acc = (cr_acc_w > cr_acc_b) ? cr_acc_w : cr_acc_b;

        if (cr_surf < 4.5) {
            fprintf(stderr, "FAIL %s: text(%s) on surface(%s) contrast %.2f < 4.50\n", de->d_name, text, surface, cr_surf);
            failures++;
        }
        if (cr_bg < 4.5) {
            fprintf(stderr, "FAIL %s: textOnBg(%s) on bg(%s) contrast %.2f < 4.50\n", de->d_name, text_on_bg, bg, cr_bg);
            failures++;
        }
        if (cr_acc < 4.5) {
            fprintf(stderr, "FAIL %s: best onAccent for accent(%s) contrast %.2f < 4.50\n", de->d_name, accent, cr_acc);
            failures++;
        }
        if (text_sub[0]) {
            double cr_sub = wcag_contrast(text_sub, surface);
            if (cr_sub < 3.5) {
                fprintf(stderr, "WARN %s: textSub(%s) on surface(%s) contrast %.2f < 3.50\n", de->d_name, text_sub, surface, cr_sub);
            }
        }

        free(raw);
    }
    closedir(dp);

    if (failures > 0) {
        fprintf(stderr, "audit-colors: %d failure(s) across %d theme(s)\n", failures, total);
        return 1;
    }
    printf("audit-colors: %d/%d pure v2 color theme(s) passed schema & WCAG >= 4.5:1\n", total, total);
    return 0;
}

/* ==========================================================================
 * Strict Plugin Manifest Validation (`validate-manifests`)
 * Rejects path traversal, missing kit/surfaces/entry files, invalid status.
 * ========================================================================== */
static bool looks_like_font_path(const char *s) {
    if (!s || !*s) return false;
    if (strchr(s, '/') != NULL) return true;
    size_t n = strlen(s);
    if (n > 4 && (str_cmp_ci(s + n - 4, ".ttf") == 0 || str_cmp_ci(s + n - 4, ".otf") == 0)) return true;
    if (n > 6 && str_cmp_ci(s + n - 6, ".woff2") == 0) return true;
    return false;
}

static void validate_subpath_map(const char *obj, const char *map_key, const char *pdir, const char *pid, bool only_paths, int *failures) {
    const char *m = json_find_key(obj, map_key);
    if (!m) return;
    const char *p = skip_ws(m);
    if (*p != '{') {
        fprintf(stderr, "FAIL %s: '%s' must be an object\n", pid, map_key);
        (*failures)++;
        return;
    }
    p++;
    while (*p) {
        p = skip_ws(p);
        if (*p == '}') break;
        if (*p == ',') { p++; continue; }
        if (*p != '"') break;
        char kname[64] = {0};
        if (!json_parse_str(p, kname, sizeof(kname))) break;
        p = skip_ws(skip_json_str(p));
        if (*p != ':') break;
        p = skip_ws(p + 1);
        char rel[256] = {0};
        if (json_parse_str(p, rel, sizeof(rel)) && rel[0]) {
            if (!only_paths || looks_like_font_path(rel)) {
                char abs_buf[PATH_MAX];
                if (!path_is_inside(pdir, rel, abs_buf)) {
                    fprintf(stderr, "FAIL %s: %s.%s path '%s' missing or escapes plugin dir\n", pid, map_key, kname, rel);
                    (*failures)++;
                }
            }
        }
        p = skip_json_val(p);
    }
}

static int cmd_validate_manifests(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "Usage: dotz-discover validate-manifests <builtin_root> [user_root]\n");
        return 2;
    }
    const char *roots[2] = { argv[2], (argc > 3) ? argv[3] : "" };
    const char *kinds[3] = { "ui", "colors", "widgets" };
    int total = 0, failures = 0;

    for (int r = 0; r < 2; r++) {
        if (!roots[r] || !*roots[r] || !is_dir(roots[r])) continue;
        for (int k = 0; k < 3; k++) {
            char seen_ids[256][128];
            size_t n_seen = 0;
            char kdir[PATH_MAX];
            int nk = snprintf(kdir, sizeof(kdir), "%s/%s", roots[r], kinds[k]);
            if (nk < 0 || (size_t)nk >= sizeof(kdir) || !is_dir(kdir)) continue;
            DIR *dp = opendir(kdir);
            if (!dp) continue;
            struct dirent *de;
            while ((de = readdir(dp)) != NULL) {
                if (de->d_name[0] == '.') continue;
                char pdir[PATH_MAX], mpath[PATH_MAX];
                int np = snprintf(pdir, sizeof(pdir), "%s/%s", kdir, de->d_name);
                if (np < 0 || (size_t)np >= sizeof(pdir)) continue;
                int nm = snprintf(mpath, sizeof(mpath), "%s/manifest.json", pdir);
                if (nm < 0 || (size_t)nm >= sizeof(mpath)) continue;
                if (!is_dir(pdir) || !is_file(mpath)) continue;
                total++;

                size_t mlen = 0;
                char *raw = read_file_all(mpath, &mlen);
                if (!raw || *skip_ws(raw) != '{') {
                    fprintf(stderr, "FAIL %s: invalid JSON manifest\n", mpath);
                    failures++;
                    free(raw);
                    continue;
                }
                const char *root = skip_ws(raw);
                char pid[128] = {0}, name[128] = {0}, entry[256] = {0}, theme_rel[256] = {0}, status[32] = {0};
                if (!json_get_str(root, "id", pid, sizeof(pid)) || !pid[0]) {
                    fprintf(stderr, "FAIL %s: missing required 'id'\n", mpath);
                    failures++;
                    snprintf(pid, sizeof(pid), "%.127s", de->d_name);
                }
                for (size_t s = 0; s < n_seen; s++) {
                    if (strcmp(seen_ids[s], pid) == 0) {
                        fprintf(stderr, "FAIL %s: duplicate plugin id '%s' in %s/\n", mpath, pid, kinds[k]);
                        failures++;
                        break;
                    }
                }
                if (n_seen < 256) snprintf(seen_ids[n_seen++], 128, "%s", pid);

                if (!json_get_str(root, "name", name, sizeof(name)) || !name[0]) {
                    fprintf(stderr, "FAIL %s: missing required 'name'\n", pid);
                    failures++;
                }
                if (json_get_str(root, "status", status, sizeof(status)) && status[0]) {
                    if (strcmp(status, "stable") != 0 && strcmp(status, "experimental") != 0 && strcmp(status, "beta") != 0) {
                        fprintf(stderr, "FAIL %s: invalid status '%s'\n", pid, status);
                        failures++;
                    }
                }
                if (json_get_str(root, "entry", entry, sizeof(entry)) && entry[0]) {
                    char abs_buf[PATH_MAX];
                    if (!path_is_inside(pdir, entry, abs_buf)) {
                        fprintf(stderr, "FAIL %s: entry '%s' missing or escapes plugin dir\n", pid, entry);
                        failures++;
                    }
                }
                if (json_get_str(root, "theme", theme_rel, sizeof(theme_rel)) && theme_rel[0]) {
                    char abs_buf[PATH_MAX];
                    if (!path_is_inside(pdir, theme_rel, abs_buf)) {
                        fprintf(stderr, "FAIL %s: theme '%s' missing or escapes plugin dir\n", pid, theme_rel);
                        failures++;
                    }
                }
                validate_subpath_map(root, "kit", pdir, pid, false, &failures);
                validate_subpath_map(root, "surfaces", pdir, pid, false, &failures);
                validate_subpath_map(root, "fonts", pdir, pid, true, &failures);
                validate_subpath_map(root, "fontFiles", pdir, pid, true, &failures);

                /* Strict v2 metadata & settings schema checks */
                int api_v = 0;
                if (json_find_key(root, "apiVersion")) {
                    if (!json_get_int(root, "apiVersion", &api_v) || api_v < 1) {
                        fprintf(stderr, "FAIL %s: apiVersion must be an integer >= 1\n", pid);
                        failures++;
                    }
                }
                char bar_pos[32] = {0};
                if (json_get_str(root, "barPosition", bar_pos, sizeof(bar_pos)) && bar_pos[0]) {
                    if (strcmp(bar_pos, "top") != 0 && strcmp(bar_pos, "bottom") != 0 &&
                        strcmp(bar_pos, "left") != 0 && strcmp(bar_pos, "right") != 0) {
                        fprintf(stderr, "FAIL %s: invalid barPosition '%s' (expected top|bottom|left|right)\n", pid, bar_pos);
                        failures++;
                    }
                }
                int reserve_h = 0;
                if (json_find_key(root, "reserveHeight")) {
                    if (!json_get_int(root, "reserveHeight", &reserve_h) || reserve_h < 0) {
                        fprintf(stderr, "FAIL %s: reserveHeight must be an integer >= 0\n", pid);
                        failures++;
                    }
                }
                const char *own_rz = json_find_key(root, "ownsReserveZone");
                if (own_rz) {
                    const char *op = skip_ws(own_rz);
                    if (strncmp(op, "true", 4) != 0 && strncmp(op, "false", 5) != 0) {
                        fprintf(stderr, "FAIL %s: ownsReserveZone must be boolean\n", pid);
                        failures++;
                    }
                }
                const char *sarr = json_find_key(root, "settings");
                if (sarr) {
                    const char *sp = skip_ws(sarr);
                    if (*sp != '[') {
                        fprintf(stderr, "FAIL %s: 'settings' must be an array\n", pid);
                        failures++;
                    } else {
                        sp++;
                        int idx = 0;
                        while (*sp) {
                            sp = skip_ws(sp);
                            if (*sp == ']') break;
                            if (*sp == ',') { sp++; continue; }
                            if (*sp != '{') {
                                fprintf(stderr, "FAIL %s: settings[%d] must be an object\n", pid, idx);
                                failures++;
                                break;
                            }
                            char skey[64] = {0}, stype[32] = {0}, slbl[128] = {0};
                            if (!json_get_str(sp, "key", skey, sizeof(skey)) || !skey[0]) {
                                fprintf(stderr, "FAIL %s: settings[%d] missing 'key'\n", pid, idx);
                                failures++;
                            }
                            if (!json_get_str(sp, "label", slbl, sizeof(slbl)) || !slbl[0]) {
                                fprintf(stderr, "FAIL %s: settings[%d] missing 'label'\n", pid, idx);
                                failures++;
                            }
                            if (!json_get_str(sp, "type", stype, sizeof(stype)) ||
                                (strcmp(stype, "bool") != 0 && strcmp(stype, "int") != 0 &&
                                 strcmp(stype, "choice") != 0 && strcmp(stype, "string") != 0 &&
                                 strcmp(stype, "color") != 0)) {
                                fprintf(stderr, "FAIL %s: settings[%d] invalid type '%s'\n", pid, idx, stype);
                                failures++;
                            } else if (strcmp(stype, "choice") == 0) {
                                const char *opts = json_find_key(sp, "options");
                                if (!opts || *skip_ws(opts) != '[') {
                                    fprintf(stderr, "FAIL %s: settings[%d] choice requires 'options' array\n", pid, idx);
                                    failures++;
                                }
                            } else if (strcmp(stype, "int") == 0) {
                                int mn = 0, mx = 0;
                                if (json_get_int(sp, "min", &mn) && json_get_int(sp, "max", &mx) && mn > mx) {
                                    fprintf(stderr, "FAIL %s: settings[%d] int min (%d) > max (%d)\n", pid, idx, mn, mx);
                                    failures++;
                                }
                            }
                            sp = skip_json_val(sp);
                            idx++;
                        }
                    }
                }
                free(raw);
            }
            closedir(dp);
        }
    }

    if (failures > 0) {
        fprintf(stderr, "validate-manifests: %d failure(s) across %d manifest(s)\n", failures, total);
        return 1;
    }
    printf("validate-manifests: %d/%d plugin manifest(s) valid\n", total, total);
    return 0;
}

/* ==========================================================================
 * Automated Isolation, Cross-Plugin & Hex-Leak Gate (`audit-isolation`)
 * ========================================================================== */
static bool is_hex_color_lit(const char *p) {
    if (*p != '#') return false;
    int n = 0;
    p++;
    while (p[n] && isxdigit((unsigned char)p[n])) n++;
    if (n != 3 && n != 6 && n != 8) return false;
    /* Must end on a quote/whitespace/punct, not inside a word like #abcxyz */
    unsigned char nxt = (unsigned char)p[n];
    return nxt == '\0' || nxt == '"' || nxt == '\'' || nxt == ' ' || nxt == ';' || nxt == ',' || nxt == ')' || nxt == '}';
}

static bool line_is_comment(const char *line) {
    while (*line == ' ' || *line == '\t') line++;
    return (line[0] == '/' && line[1] == '/') || (line[0] == '/' && line[1] == '*') || line[0] == '*';
}

static void strip_inline_comment(char *line) {
    bool in_str = false;
    char quote = '\0';
    for (char *p = line; *p; p++) {
        if (in_str) {
            if (*p == '\\' && p[1]) { p++; continue; }
            if (*p == quote) in_str = false;
        } else {
            if (*p == '"' || *p == '\'') { in_str = true; quote = *p; }
            else if (*p == '/' && p[1] == '/') { *p = '\0'; return; }
        }
    }
}

static void scan_file_for_hex(const char *path, int *failures) {
    size_t len = 0;
    char *raw = read_file_all(path, &len);
    if (!raw) return;
    int ln = 1;
    char *line = raw;
    while (*line) {
        char *nl = strchr(line, '\n');
        if (nl) *nl = '\0';
        if (!line_is_comment(line)) {
            strip_inline_comment(line);
            for (const char *p = line; *p; p++) {
                if (*p == '#' && is_hex_color_lit(p)) {
                    fprintf(stderr, "FAIL hex-leak %s:%d: raw color literal found\n", path, ln);
                    (*failures)++;
                    break;
                }
            }
        }
        if (!nl) break;
        line = nl + 1;
        ln++;
    }
    free(raw);
}

static bool has_ext_ci(const char *name, const char *ext) {
    size_t n = strlen(name), e = strlen(ext);
    return n > e && str_cmp_ci(name + n - e, ext) == 0;
}

static bool is_scannable_plugin_file(const char *name) {
    return has_ext_ci(name, ".qml") || has_ext_ci(name, ".js") ||
           has_ext_ci(name, ".json") || strcmp(name, "qmldir") == 0;
}

static bool line_imports_module(const char *line, const char *mod) {
    while (*line == ' ' || *line == '\t') line++;
    if (strncmp(line, "import", 6) != 0) return false;
    line += 6;
    if (*line != ' ' && *line != '\t') return false;
    while (*line == ' ' || *line == '\t') line++;
    size_t ml = strlen(mod);
    if (strncmp(line, mod, ml) != 0) return false;
    char nxt = line[ml];
    return nxt == '\0' || nxt == ' ' || nxt == '\t' || nxt == ';' || nxt == '.' || nxt == '\r' || nxt == '\n';
}

/* Returns true if a relative quoted path ("../...") escapes above `rel_depth`. */
static bool path_escapes_depth(const char *str, int rel_depth) {
    int depth = rel_depth;
    const char *p = str;
    while (*p && *p != '"' && *p != '\'') {
        if (p[0] == '.' && p[1] == '.' && (p[2] == '/' || p[2] == '\0' || p[2] == '"' || p[2] == '\'')) {
            depth--;
            if (depth < 0) return true;
            p += 2;
            if (*p == '/') p++;
            continue;
        }
        if (p[0] == '.' && p[1] == '/') { p += 2; continue; }
        /* Descend one path segment */
        const char *slash = strchr(p, '/');
        const char *q = strpbrk(p, "\"'");
        if (!slash || (q && slash > q)) break;
        if (slash > p) depth++;
        p = slash + 1;
    }
    return false;
}

static bool line_has_escaping_relpath(const char *line, int rel_depth) {
    /* Check `import "..."` and `Qt.resolvedUrl("...")` for relative escapes above plugin root */
    const char *trimmed = line;
    while (*trimmed == ' ' || *trimmed == '\t') trimmed++;
    bool is_imp = (strncmp(trimmed, "import", 6) == 0 && (trimmed[6] == ' ' || trimmed[6] == '\t'));
    const char *url = strstr(line, "Qt.resolvedUrl(");
    if (!is_imp && !url) return false;

    const char *start = is_imp ? trimmed : url;
    for (const char *p = start; *p; p++) {
        if (*p == '"' || *p == '\'') {
            char q = *p;
            const char *val = p + 1;
            if (strncmp(val, "../", 3) == 0 || strcmp(val, "..") == 0) {
                if (path_escapes_depth(val, rel_depth)) return true;
            }
            p = val;
            while (*p && *p != q) p++;
            if (!*p) break;
        }
    }
    return false;
}

static void scan_plugin_isolation_file(const char *path, const char *self_id, int rel_depth,
                                       char **other_ids, size_t n_others,
                                       const char *allow_components_id, int *failures) {
    size_t len = 0;
    char *raw = read_file_all(path, &len);
    if (!raw) return;
    bool is_qml_or_js = has_ext_ci(path, ".qml") || has_ext_ci(path, ".js");
    bool is_qml = has_ext_ci(path, ".qml");
    bool allow_comps = (allow_components_id && allow_components_id[0] && strcmp(self_id, allow_components_id) == 0);
    int ln = 1;
    char *line = raw;
    while (*line) {
        char *nl = strchr(line, '\n');
        if (nl) *nl = '\0';
        if (!line_is_comment(line)) {
            if (is_qml_or_js) strip_inline_comment(line);
            for (size_t i = 0; i < n_others; i++) {
                if (strcmp(other_ids[i], self_id) == 0) continue;
                char pat1[256], pat2[256];
                snprintf(pat1, sizeof(pat1), "../%s", other_ids[i]);
                snprintf(pat2, sizeof(pat2), "plugins/ui/%s", other_ids[i]);
                if (strstr(line, pat1) || strstr(line, pat2)) {
                    fprintf(stderr, "FAIL cross-plugin %s:%d: references plugin '%s'\n", path, ln, other_ids[i]);
                    (*failures)++;
                }
            }
            if (is_qml_or_js && line_has_escaping_relpath(line, rel_depth)) {
                fprintf(stderr, "FAIL path-escape %s:%d: relative path escapes plugin directory\n", path, ln);
                (*failures)++;
            }
            if (is_qml) {
                if (line_imports_module(line, "qs.components") && !allow_comps) {
                    fprintf(stderr, "FAIL layer-leak %s:%d: UI plugin imports qs.components\n", path, ln);
                    (*failures)++;
                }
                if (line_imports_module(line, "qs.modules")) {
                    fprintf(stderr, "FAIL layer-leak %s:%d: UI plugin imports qs.modules\n", path, ln);
                    (*failures)++;
                }
            }
        }
        if (!nl) break;
        line = nl + 1;
        ln++;
    }
    free(raw);
}

static void scan_plugin_isolation_dir(const char *dir, const char *self_id, int rel_depth,
                                      char **other_ids, size_t n_others,
                                      const char *allow_components_id, int *failures) {
    if (!is_dir(dir)) return;
    DIR *dp = opendir(dir);
    if (!dp) return;
    struct dirent *de;
    while ((de = readdir(dp)) != NULL) {
        if (de->d_name[0] == '.') continue;
        char full[PATH_MAX];
        int n = snprintf(full, sizeof(full), "%s/%s", dir, de->d_name);
        if (n < 0 || (size_t)n >= sizeof(full)) continue;
        if (is_dir(full)) {
            scan_plugin_isolation_dir(full, self_id, rel_depth + 1, other_ids, n_others, allow_components_id, failures);
        } else if (is_scannable_plugin_file(de->d_name)) {
            scan_plugin_isolation_file(full, self_id, rel_depth, other_ids, n_others, allow_components_id, failures);
        }
    }
    closedir(dp);
}

static void scan_hardcoded_and_imports(const char *path, char **plugin_ids, size_t n_ids,
                                       bool check_ids, bool forbid_modules, bool forbid_components,
                                       bool forbid_core, bool forbid_plugins_path, int *failures) {
    if (!is_file(path)) return;
    size_t len = 0;
    char *raw = read_file_all(path, &len);
    if (!raw) return;
    bool is_qml = has_ext_ci(path, ".qml");
    int ln = 1;
    char *line = raw;
    while (*line) {
        char *nl = strchr(line, '\n');
        if (nl) *nl = '\0';
        if (!line_is_comment(line)) {
            strip_inline_comment(line);
            if (check_ids) {
                for (size_t i = 0; i < n_ids; i++) {
                    char q1[160];
                    snprintf(q1, sizeof(q1), "\"%s\"", plugin_ids[i]);
                    if (strstr(line, q1)) {
                        fprintf(stderr, "FAIL core-leak %s:%d: hardcoded plugin id %s\n", path, ln, q1);
                        (*failures)++;
                    }
                }
            }
            if (is_qml) {
                if (forbid_modules && line_imports_module(line, "qs.modules")) {
                    fprintf(stderr, "FAIL layer-leak %s:%d: forbidden import qs.modules\n", path, ln);
                    (*failures)++;
                }
                if (forbid_components && line_imports_module(line, "qs.components")) {
                    fprintf(stderr, "FAIL layer-leak %s:%d: forbidden import qs.components\n", path, ln);
                    (*failures)++;
                }
                if (forbid_core && line_imports_module(line, "qs.core")) {
                    fprintf(stderr, "FAIL layer-leak %s:%d: forbidden import qs.core\n", path, ln);
                    (*failures)++;
                }
            }
            if (forbid_plugins_path) {
                for (size_t i = 0; i < n_ids; i++) {
                    char pat[256];
                    snprintf(pat, sizeof(pat), "plugins/ui/%s", plugin_ids[i]);
                    if (strstr(line, pat)) {
                        fprintf(stderr, "FAIL layer-leak %s:%d: forbidden reference to %s\n", path, ln, pat);
                        (*failures)++;
                    }
                }
                const char *trimmed = line;
                while (*trimmed == ' ' || *trimmed == '\t') trimmed++;
                bool is_load = (strncmp(trimmed, "import", 6) == 0 && (trimmed[6] == ' ' || trimmed[6] == '\t'))
                    || strstr(line, "Qt.resolvedUrl(") != NULL;
                if (is_load && strstr(line, "plugins/ui/")) {
                    fprintf(stderr, "FAIL layer-leak %s:%d: forbidden import/url into plugins/ui/\n", path, ln);
                    (*failures)++;
                }
            }
        }
        if (!nl) break;
        line = nl + 1;
        ln++;
    }
    free(raw);
}

static void scan_dir_recursive_isolation(const char *dir, char **plugin_ids, size_t n_ids,
                                         bool check_ids, bool check_hex, bool forbid_modules,
                                         bool forbid_components, bool forbid_core,
                                         bool forbid_plugins_path, int *failures) {
    if (!is_dir(dir)) return;
    DIR *dp = opendir(dir);
    if (!dp) return;
    struct dirent *de;
    while ((de = readdir(dp)) != NULL) {
        if (de->d_name[0] == '.') continue;
        char full[PATH_MAX];
        int n = snprintf(full, sizeof(full), "%s/%s", dir, de->d_name);
        if (n < 0 || (size_t)n >= sizeof(full)) continue;
        if (is_dir(full)) {
            scan_dir_recursive_isolation(full, plugin_ids, n_ids, check_ids, check_hex,
                                         forbid_modules, forbid_components, forbid_core,
                                         forbid_plugins_path, failures);
        } else if (has_ext_ci(de->d_name, ".qml") || has_ext_ci(de->d_name, ".js")) {
            scan_hardcoded_and_imports(full, plugin_ids, n_ids, check_ids, forbid_modules,
                                       forbid_components, forbid_core, forbid_plugins_path, failures);
            if (check_hex && has_ext_ci(de->d_name, ".qml")) scan_file_for_hex(full, failures);
        }
    }
    closedir(dp);
}

static int cmd_audit_isolation(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "Usage: dotz-discover audit-isolation <dotz_root> [--allow-components=<plugin-id>]\n");
        return 2;
    }
    const char *root = argv[2];
    const char *allow_components_id = NULL;
    for (int i = 3; i < argc; i++) {
        if (strncmp(argv[i], "--allow-components=", 19) == 0) allow_components_id = argv[i] + 19;
    }
    int failures = 0;

    /* 1. Gather all UI plugin IDs dynamically (zero hardcoded names!) */
    char ui_dir[PATH_MAX];
    int nu = snprintf(ui_dir, sizeof(ui_dir), "%s/plugins/ui", root);
    if (nu < 0 || (size_t)nu >= sizeof(ui_dir)) return 2;

    char **ids = NULL;
    size_t n_ids = 0, ids_cap = 0;
    if (is_dir(ui_dir)) {
        DIR *dp = opendir(ui_dir);
        if (dp) {
            struct dirent *de;
            while ((de = readdir(dp)) != NULL) {
                if (de->d_name[0] == '.') continue;
                char pdir[PATH_MAX];
                int np = snprintf(pdir, sizeof(pdir), "%s/%s", ui_dir, de->d_name);
                if (np < 0 || (size_t)np >= sizeof(pdir)) continue;
                if (is_dir(pdir)) {
                    if (n_ids == ids_cap) {
                        size_t ncap = ids_cap ? ids_cap * 2 : 16;
                        char **tmp = realloc(ids, ncap * sizeof(*ids));
                        if (!tmp) break;
                        ids = tmp;
                        ids_cap = ncap;
                    }
                    char *dup = strdup(de->d_name);
                    if (dup) ids[n_ids++] = dup;
                }
            }
            closedir(dp);
        }
    }

    /* 2. Zero cross-plugin refs, path escapes, or forbidden imports across plugins/ui/<id>/ and plugins/widgets/<id>/ */
    for (size_t i = 0; i < n_ids; i++) {
        char pdir[PATH_MAX];
        int np2 = snprintf(pdir, sizeof(pdir), "%s/%s", ui_dir, ids[i]);
        if (np2 < 0 || (size_t)np2 >= sizeof(pdir)) continue;
        scan_plugin_isolation_dir(pdir, ids[i], 0, ids, n_ids, allow_components_id, &failures);
    }
    char w_dir[PATH_MAX];
    if (snprintf(w_dir, sizeof(w_dir), "%s/plugins/widgets", root) < (int)sizeof(w_dir) && is_dir(w_dir)) {
        DIR *wdp = opendir(w_dir);
        if (wdp) {
            struct dirent *de;
            while ((de = readdir(wdp)) != NULL) {
                if (de->d_name[0] == '.') continue;
                char pdir[PATH_MAX];
                int np = snprintf(pdir, sizeof(pdir), "%s/%s", w_dir, de->d_name);
                if (np > 0 && (size_t)np < sizeof(pdir) && is_dir(pdir)) {
                    scan_plugin_isolation_dir(pdir, de->d_name, 0, ids, n_ids, NULL, &failures);
                }
            }
            closedir(wdp);
        }
    }

    /* 3. Shell host, ALL services/, ALL theme/, and recursive core/ */
    char path_buf[PATH_MAX];
    if (snprintf(path_buf, sizeof(path_buf), "%s/shell.qml", root) < (int)sizeof(path_buf)) {
        scan_hardcoded_and_imports(path_buf, ids, n_ids, true, false, true, false, true, &failures);
    }
    if (snprintf(path_buf, sizeof(path_buf), "%s/services", root) < (int)sizeof(path_buf)) {
        scan_dir_recursive_isolation(path_buf, ids, n_ids, true, false, true, true, true, true, &failures);
    }
    if (snprintf(path_buf, sizeof(path_buf), "%s/theme", root) < (int)sizeof(path_buf)) {
        scan_dir_recursive_isolation(path_buf, ids, n_ids, true, false, true, true, true, true, &failures);
    }
    if (snprintf(path_buf, sizeof(path_buf), "%s/core", root) < (int)sizeof(path_buf)) {
        scan_dir_recursive_isolation(path_buf, ids, n_ids, true, true, true, true, false, true, &failures);
    }

    /* 4. Zero plugins/ui/ references inside modules/ or components/ */
    if (snprintf(path_buf, sizeof(path_buf), "%s/modules", root) < (int)sizeof(path_buf)) {
        scan_dir_recursive_isolation(path_buf, ids, n_ids, false, false, false, false, false, true, &failures);
    }
    if (snprintf(path_buf, sizeof(path_buf), "%s/components", root) < (int)sizeof(path_buf)) {
        scan_dir_recursive_isolation(path_buf, ids, n_ids, false, false, false, false, false, true, &failures);
    }

    /* 5. Zero hardcoded UI plugin IDs in utils/ (except legacy saved-data enums) */
    char utils_dir[PATH_MAX];
    int n_ud = snprintf(utils_dir, sizeof(utils_dir), "%s/utils", root);
    if (n_ud > 0 && (size_t)n_ud < sizeof(utils_dir) && is_dir(utils_dir)) {
        DIR *udp = opendir(utils_dir);
        if (udp) {
            struct dirent *de;
            while ((de = readdir(udp)) != NULL) {
                size_t dn = strlen(de->d_name);
                if (dn > 3 && strcmp(de->d_name + dn - 3, ".js") == 0) {
                    if (strcmp(de->d_name, "depthPresets.js") == 0 ||
                        strcmp(de->d_name, "widgetRegistry.js") == 0 ||
                        strcmp(de->d_name, "chromeContract.js") == 0) continue;
                    char full[PATH_MAX];
                    int nf = snprintf(full, sizeof(full), "%s/%s", utils_dir, de->d_name);
                    if (nf > 0 && (size_t)nf < sizeof(full)) {
                        scan_hardcoded_and_imports(full, ids, n_ids, true, false, false, false, false, &failures);
                    }
                }
            }
            closedir(udp);
        }
    }

    for (size_t i = 0; i < n_ids; i++) free(ids[i]);
    free(ids);

    if (failures > 0) {
        fprintf(stderr, "audit-isolation: %d isolation violation(s) found\n", failures);
        return 1;
    }
    printf("audit-isolation: passed (%zu UI plugins isolated, 0 cross-plugin refs, 0 path escapes, 0 core leaks, 0 raw hexes in core/)\n", n_ids);
    return 0;
}

/* ==========================================================================
 * Native C11 Plugin Scaffolder (`scaffold`)
 * Generates valid ui / colors / widget / bar-widget starters in < 1 ms!
 * ========================================================================== */
static bool valid_slug(const char *s) {
    if (!s || !*s) return false;
    for (const char *p = s; *p; p++) {
        if (!(islower((unsigned char)*p) || isdigit((unsigned char)*p) || *p == '-')) return false;
    }
    return true;
}

static bool mkdir_p(const char *path) {
    char tmp[PATH_MAX];
    int n = snprintf(tmp, sizeof(tmp), "%s", path);
    if (n < 0 || (size_t)n >= sizeof(tmp)) return false;
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            if (mkdir(tmp, 0755) != 0 && errno != EEXIST) return false;
            *p = '/';
        }
    }
    return mkdir(tmp, 0755) == 0 || errno == EEXIST;
}

static bool write_text_file(const char *path, const char *content) {
    FILE *f = fopen(path, "wb");
    if (!f) return false;
    size_t n = strlen(content);
    bool ok = (fwrite(content, 1, n, f) == n);
    fclose(f);
    return ok;
}

static int cmd_scaffold(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "Usage: dotz-discover scaffold <ui|colors|widget|bar-widget> <id> [out_root]\n");
        return 2;
    }
    const char *kind = argv[2];
    const char *id = argv[3];
    if (!valid_slug(id)) {
        fprintf(stderr, "Invalid plugin id '%s' (use lowercase letters, digits, hyphens)\n", id);
        return 2;
    }

    char base_root[PATH_MAX];
    if (argc > 4 && argv[4][0]) {
        snprintf(base_root, sizeof(base_root), "%s", argv[4]);
    } else {
        const char *xdg = getenv("XDG_CONFIG_HOME");
        const char *home = getenv("HOME");
        if (xdg && xdg[0]) snprintf(base_root, sizeof(base_root), "%s/dotz", xdg);
        else snprintf(base_root, sizeof(base_root), "%s/.config/dotz", home ? home : ".");
    }

    char target[PATH_MAX], fpath[PATH_MAX], content[4096];
    if (strcmp(kind, "colors") == 0) {
        int nt = snprintf(target, sizeof(target), "%s/colors", base_root);
        if (nt < 0 || (size_t)nt >= sizeof(target) || !mkdir_p(target)) return 1;
        int nf = snprintf(fpath, sizeof(fpath), "%s/%s.json", target, id);
        if (nf < 0 || (size_t)nf >= sizeof(fpath)) return 1;
        snprintf(content, sizeof(content),
            "{\n"
            "  \"schema\": 2,\n"
            "  \"id\": \"%s\",\n"
            "  \"name\": \"%s\",\n"
            "  \"kind\": \"dark\",\n"
            "  \"author\": \"community\",\n"
            "  \"description\": \"Custom pure v2 color palette.\",\n"
            "  \"colors\": {\n"
            "    \"bg\": \"#161B28\",\n"
            "    \"bgAlt\": \"#0E121C\",\n"
            "    \"surface\": \"#1D2436\",\n"
            "    \"surfaceDeep\": \"#131826\",\n"
            "    \"surfaceNav\": \"#1A2030\",\n"
            "    \"surfaceRow\": \"#181E2E\",\n"
            "    \"surfaceRowAlt\": \"#20283C\",\n"
            "    \"surfaceHover\": \"#2A3450\",\n"
            "    \"surfaceDisabled\": \"#141926\",\n"
            "    \"border\": \"#2F3B59\",\n"
            "    \"borderStrong\": \"#0A0D14\",\n"
            "    \"track\": \"#252F47\",\n"
            "    \"tagFill\": \"#2B3552\",\n"
            "    \"scrim\": \"#080B12\",\n"
            "    \"shadow\": \"#06080E\",\n"
            "    \"text\": \"#EEF2FA\",\n"
            "    \"textOnBg\": \"#EEF2FA\",\n"
            "    \"textBody\": \"#D4DCEE\",\n"
            "    \"textSub\": \"#9FB0D4\",\n"
            "    \"textDim\": \"#7C8DB2\",\n"
            "    \"textPlaceholder\": \"#8899BD\",\n"
            "    \"textDisabled\": \"#627091\",\n"
            "    \"accent\": \"#4C7DF0\",\n"
            "    \"accentDeep\": \"#335BC2\",\n"
            "    \"secondary\": \"#F0C850\",\n"
            "    \"secondaryDeep\": \"#C49A2C\",\n"
            "    \"danger\": \"#E05263\",\n"
            "    \"dangerDeep\": \"#B03645\",\n"
            "    \"success\": \"#38C27C\",\n"
            "    \"successDeep\": \"#23945B\",\n"
            "    \"info\": \"#48CBF2\",\n"
            "    \"infoDeep\": \"#2196BD\",\n"
            "    \"warning\": \"#F0C850\",\n"
            "    \"white\": \"#F6F8FC\"\n"
            "  }\n"
            "}\n", id, id);
        if (!write_text_file(fpath, content)) return 1;
        printf("Created pure v2 color theme: %s\n", fpath);
        return 0;
    }

    if (strcmp(kind, "ui") == 0) {
        int nt = snprintf(target, sizeof(target), "%s/plugins/ui/%s", base_root, id);
        if (nt < 0 || (size_t)nt >= sizeof(target) || !mkdir_p(target)) return 1;
        int nm = snprintf(fpath, sizeof(fpath), "%s/manifest.json", target);
        if (nm < 0 || (size_t)nm >= sizeof(fpath)) return 1;
        snprintf(content, sizeof(content),
            "{\n"
            "  \"apiVersion\": 2,\n"
            "  \"id\": \"%s\",\n"
            "  \"kind\": \"ui\",\n"
            "  \"name\": \"%s\",\n"
            "  \"version\": \"1.0.0\",\n"
            "  \"author\": \"community\",\n"
            "  \"status\": \"experimental\",\n"
            "  \"description\": \"Custom theme-reactive dotz UI skin.\",\n"
            "  \"barPosition\": \"top\",\n"
            "  \"reserveHeight\": 44,\n"
            "  \"entry\": \"Shell.qml\",\n"
            "  \"recommendedColorTheme\": \"tokyo-night\",\n"
            "  \"chrome\": {\n"
            "    \"style\": \"flat\",\n"
            "    \"surfaceStyle\": \"rounded\",\n"
            "    \"radius\": 8,\n"
            "    \"borderWidth\": 1,\n"
            "    \"shadowMode\": \"none\",\n"
            "    \"usePixelIcons\": false,\n"
            "    \"useCutoutText\": false,\n"
            "    \"showRings\": false\n"
            "  },\n"
            "  \"fonts\": {\n"
            "    \"title\": \"JetBrainsMono Nerd Font\",\n"
            "    \"display\": \"JetBrainsMono Nerd Font\",\n"
            "    \"body\": \"sans-serif\",\n"
            "    \"mono\": \"JetBrainsMono Nerd Font\",\n"
            "    \"uiMono\": \"JetBrainsMono Nerd Font\",\n"
            "    \"weightBold\": 600,\n"
            "    \"weightHeavy\": 700\n"
            "  }\n"
            "}\n", id, id);
        if (!write_text_file(fpath, content)) return 1;
        int ne = snprintf(fpath, sizeof(fpath), "%s/Shell.qml", target);
        if (ne < 0 || (size_t)ne >= sizeof(fpath)) return 1;
        const char *shell_qml =
            "import QtQuick\n"
            "import Quickshell\n"
            "import Quickshell.Wayland\n"
            "import qs.theme\n"
            "import qs.services\n"
            "import qs.core.kit\n"
            "import qs.core.surfaces\n"
            "\n"
            "Item {\n"
            "    PanelWindow {\n"
            "        anchors { top: true; left: true; right: true }\n"
            "        implicitHeight: 40\n"
            "        color: Theme.surface\n"
            "        WlrLayershell.layer: WlrLayer.Top\n"
            "        WlrLayershell.namespace: \"dotz-custom-bar\"\n"
            "        Row {\n"
            "            anchors.fill: parent\n"
            "            anchors.leftMargin: 12\n"
            "            anchors.rightMargin: 12\n"
            "            spacing: 8\n"
            "            DotzButton { text: \"Hub\"; compact: true; anchors.verticalCenter: parent.verticalCenter; onClicked: ShellState.togglePanel(\"dashboard\") }\n"
            "            DotzButton { text: \"Apps\"; compact: true; anchors.verticalCenter: parent.verticalCenter; onClicked: ShellState.toggleLauncherMode(\"\") }\n"
            "            DotzButton { text: \"Settings\"; compact: true; anchors.verticalCenter: parent.verticalCenter; onClicked: ShellState.openSettings(\"home\") }\n"
            "        }\n"
            "        Text {\n"
            "            anchors.centerIn: parent\n"
            "            text: Time.timeDisplay\n"
            "            color: Theme.uiText\n"
            "            font.family: Theme.uiMonoFamily\n"
            "            font.bold: true\n"
            "        }\n"
            "    }\n"
            "    LazyLoader {\n"
            "        active: ShellState.panel === \"dashboard\"\n"
            "        PanelWindow {\n"
            "            anchors { top: true; left: true; right: true; bottom: true }\n"
            "            color: Qt.alpha(Theme.scrim, 0.45)\n"
            "            WlrLayershell.layer: WlrLayer.Overlay\n"
            "            MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }\n"
            "            HubSurface { anchors.centerIn: parent; width: 640; height: 480 }\n"
            "        }\n"
            "    }\n"
            "}\n";
        if (!write_text_file(fpath, shell_qml)) return 1;
        printf("Created UI plugin starter: %s\n", target);
        return 0;
    }

    if (strcmp(kind, "widget") == 0 || strcmp(kind, "bar-widget") == 0) {
        const char *sub = (strcmp(kind, "widget") == 0) ? "widgets" : "bar-widgets";
        int nt = snprintf(target, sizeof(target), "%s/plugins/%s/%s", base_root, sub, id);
        if (nt < 0 || (size_t)nt >= sizeof(target) || !mkdir_p(target)) return 1;
        int nm = snprintf(fpath, sizeof(fpath), "%s/manifest.json", target);
        if (nm < 0 || (size_t)nm >= sizeof(fpath)) return 1;
        snprintf(content, sizeof(content),
            "{\n"
            "  \"apiVersion\": 2,\n"
            "  \"id\": \"%s\",\n"
            "  \"kind\": \"%s\",\n"
            "  \"name\": \"%s\",\n"
            "  \"version\": \"1.0.0\",\n"
            "  \"author\": \"community\",\n"
            "  \"status\": \"stable\",\n"
            "  \"description\": \"Custom dotz %s plugin.\",\n"
            "  \"entry\": \"Widget.qml\"\n"
            "}\n", id, sub, id, kind);
        if (!write_text_file(fpath, content)) return 1;
        int ne = snprintf(fpath, sizeof(fpath), "%s/Widget.qml", target);
        if (ne < 0 || (size_t)ne >= sizeof(fpath)) return 1;
        const char *w_qml =
            "import QtQuick\n"
            "import qs.theme\n"
            "import qs.core.kit\n"
            "\n"
            "DotzBadge {\n"
            "    text: \"Hello dotz!\"\n"
            "    tone: \"accent\"\n"
            "}\n";
        if (!write_text_file(fpath, w_qml)) return 1;
        printf("Created %s plugin starter: %s\n", kind, target);
        return 0;
    }

    fprintf(stderr, "Unknown scaffold kind: %s (expected ui|colors|widget|bar-widget)\n", kind);
    return 2;
}

/* ==========================================================================
 * Tiny User State Export / Import (`export-state`, `import-state`)
 * Exports ONLY top-level *.json from ~/.config/dotz and ~/.local/share/dotz
 * (strictly excludes depth-venv, caches, and binary images!). Written 0600.
 * ========================================================================== */
static void get_state_dirs(char cfg_dir[PATH_MAX], char data_dir[PATH_MAX]) {
    const char *xc = getenv("XDG_CONFIG_HOME");
    const char *xd = getenv("XDG_DATA_HOME");
    const char *home = getenv("HOME");
    if (!home || !home[0]) home = ".";
    if (xc && xc[0]) snprintf(cfg_dir, PATH_MAX, "%.3900s/dotz", xc);
    else snprintf(cfg_dir, PATH_MAX, "%.3900s/.config/dotz", home);
    if (xd && xd[0]) snprintf(data_dir, PATH_MAX, "%.3900s/dotz", xd);
    else snprintf(data_dir, PATH_MAX, "%.3900s/.local/share/dotz", home);
}

static bool write_text_file_0600(const char *path, const char *content, size_t len) {
    char dir[PATH_MAX], tmp[PATH_MAX];
    int dn = snprintf(dir, sizeof(dir), "%s", path);
    if (dn <= 0 || (size_t)dn >= sizeof(dir)) return false;
    char *slash = strrchr(dir, '/');
    if (slash) {
        if (slash == dir) dir[1] = '\0';
        else *slash = '\0';
    } else {
        strcpy(dir, ".");
    }
    int tn = snprintf(tmp, sizeof(tmp), "%.3900s/.dotz-state-XXXXXX", dir);
    if (tn <= 0 || (size_t)tn >= sizeof(tmp)) return false;
    int fd = mkstemp(tmp);
    if (fd < 0) return false;
    (void)fchmod(fd, 0600);
    size_t off = 0;
    while (off < len) {
        ssize_t w = write(fd, content + off, len - off);
        if (w <= 0) { close(fd); unlink(tmp); return false; }
        off += (size_t)w;
    }
    if (close(fd) != 0 || rename(tmp, path) != 0) {
        unlink(tmp);
        return false;
    }
    return true;
}

static bool has_txt_ext(const char *name) {
    size_t len = strlen(name);
    return len > 4 && strcmp(name + len - 4, ".txt") == 0;
}

static bool safe_blob_filename(const char *fn) {
    if (!fn || !*fn || !has_txt_ext(fn)) return false;
    if (strchr(fn, '/') || strchr(fn, '\\') || strstr(fn, "..")) return false;
    return true;
}

static void export_ext_dir(Buf *out, const char *dir, bool (*ext_fn)(const char *), const char *skip_name, bool *first, int *count) {
    if (!is_dir(dir)) return;
    DIR *dp = opendir(dir);
    if (!dp) return;
    struct dirent *de;
    while ((de = readdir(dp)) != NULL) {
        if (de->d_name[0] == '.' || !ext_fn(de->d_name)) continue;
        if (skip_name && strcmp(de->d_name, skip_name) == 0) continue;
        char full[PATH_MAX];
        int n = snprintf(full, sizeof(full), "%s/%s", dir, de->d_name);
        if (n < 0 || (size_t)n >= sizeof(full) || !is_file(full)) continue;
        size_t len = 0;
        char *raw = read_file_all(full, &len);
        if (!raw) continue;
        if (!*first) buf_append(out, ",");
        *first = false;
        buf_json_str(out, de->d_name);
        buf_append(out, ":");
        buf_json_str(out, raw);
        free(raw);
        (*count)++;
    }
    closedir(dp);
}

static void export_json_dir(Buf *out, const char *dir, bool *first, int *count) {
    export_ext_dir(out, dir, has_json_ext, NULL, first, count);
}

static int cmd_export_state(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "Usage: dotz-discover export-state <out.json> [--include-clipboard]\n");
        return 2;
    }
    const char *out_path = NULL;
    bool include_clipboard = false;
    for (int i = 2; i < argc; i++) {
        if (strcmp(argv[i], "--include-clipboard") == 0) include_clipboard = true;
        else if (!out_path) out_path = argv[i];
    }
    if (!out_path) {
        fprintf(stderr, "Usage: dotz-discover export-state <out.json> [--include-clipboard]\n");
        return 2;
    }
    char cfg_dir[PATH_MAX], data_dir[PATH_MAX], colors_dir[PATH_MAX], blobs_dir[PATH_MAX];
    get_state_dirs(cfg_dir, data_dir);
    snprintf(colors_dir, sizeof(colors_dir), "%.3900s/colors", cfg_dir);
    snprintf(blobs_dir, sizeof(blobs_dir), "%.3900s/clipboard-blobs", data_dir);

    Buf out;
    buf_init(&out);
    int n_cfg = 0, n_data = 0, n_colors = 0, n_blobs = 0;
    bool first = true;
    buf_append(&out, "{\"format\":\"dotz-state\",\"version\":1,\"config\":{");
    export_json_dir(&out, cfg_dir, &first, &n_cfg);
    first = true;
    buf_append(&out, "},\"colors\":{");
    export_json_dir(&out, colors_dir, &first, &n_colors);
    first = true;
    buf_append(&out, "},\"data\":{");
    export_ext_dir(&out, data_dir, has_json_ext, include_clipboard ? NULL : "clipboard.json", &first, &n_data);
    first = true;
    buf_append(&out, "},\"blobs\":{");
    if (include_clipboard) {
        export_ext_dir(&out, blobs_dir, has_txt_ext, NULL, &first, &n_blobs);
    }
    buf_append(&out, "}}\n");

    if (!out.data || !write_text_file_0600(out_path, out.data, out.len)) {
        fprintf(stderr, "Failed writing state bundle to %s\n", out_path);
        buf_free(&out);
        return 1;
    }
    printf("{\"ok\":true,\"path\":");
    Buf pbuf; buf_init(&pbuf); buf_json_str(&pbuf, out_path);
    if (pbuf.data) fputs(pbuf.data, stdout); else fputs("\"\"", stdout);
    buf_free(&pbuf);
    printf(",\"includeClipboard\":%s,\"configFiles\":%d,\"colorFiles\":%d,\"dataFiles\":%d,\"blobFiles\":%d,\"bytes\":%zu}\n",
           include_clipboard ? "true" : "false", n_cfg, n_colors, n_data, n_blobs, out.len);
    buf_free(&out);
    return 0;
}

static bool safe_json_filename(const char *fn) {
    if (!fn || !*fn || !has_json_ext(fn)) return false;
    if (strchr(fn, '/') || strchr(fn, '\\') || strstr(fn, "..")) return false;
    return true;
}

static int import_obj_with_filter(const char *obj, const char *dest_dir, bool (*name_ok)(const char *)) {
    if (!obj) return 0;
    const char *p = skip_ws(obj);
    if (*p != '{') return 0;
    if (!mkdir_p(dest_dir)) return 0;
    p++;
    int restored = 0;
    while (*p) {
        p = skip_ws(p);
        if (*p == '}') break;
        if (*p == ',') { p++; continue; }
        if (*p != '"') break;
        char fname[128] = {0};
        if (!json_parse_str(p, fname, sizeof(fname))) break;
        p = skip_ws(skip_json_str(p));
        if (*p != ':') break;
        p = skip_ws(p + 1);
        const char *val_end = skip_json_val(p);
        if (name_ok(fname) && *p == '"') {
            size_t cap = (size_t)(val_end - p) + 4;
            char *decoded = malloc(cap);
            if (decoded && json_parse_str(p, decoded, cap)) {
                char out_path[PATH_MAX];
                int n = snprintf(out_path, sizeof(out_path), "%s/%s", dest_dir, fname);
                if (n > 0 && (size_t)n < sizeof(out_path)) {
                    if (write_text_file_0600(out_path, decoded, strlen(decoded))) restored++;
                }
            }
            free(decoded);
        }
        p = val_end;
    }
    return restored;
}

static int import_json_obj(const char *obj, const char *dest_dir) {
    return import_obj_with_filter(obj, dest_dir, safe_json_filename);
}

static int cmd_import_state(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "Usage: dotz-discover import-state <in.json>\n");
        return 2;
    }
    size_t len = 0;
    char *raw = read_file_all(argv[2], &len);
    if (!raw || *skip_ws(raw) != '{') {
        fprintf(stderr, "Invalid state bundle: %s\n", argv[2]);
        free(raw);
        return 1;
    }
    const char *root = skip_ws(raw);
    char fmt[64] = {0};
    int ver = 0;
    if (!json_get_str(root, "format", fmt, sizeof(fmt)) || strcmp(fmt, "dotz-state") != 0 ||
        !json_get_int(root, "version", &ver) || ver != 1) {
        fprintf(stderr, "Invalid state bundle header (expected format=dotz-state, version=1): %s\n", argv[2]);
        free(raw);
        return 1;
    }
    char cfg_dir[PATH_MAX], data_dir[PATH_MAX], colors_dir[PATH_MAX], blobs_dir[PATH_MAX];
    get_state_dirs(cfg_dir, data_dir);
    snprintf(colors_dir, sizeof(colors_dir), "%.3900s/colors", cfg_dir);
    snprintf(blobs_dir, sizeof(blobs_dir), "%.3900s/clipboard-blobs", data_dir);
    int n_cfg = import_json_obj(json_find_key(root, "config"), cfg_dir);
    int n_colors = import_json_obj(json_find_key(root, "colors"), colors_dir);
    int n_data = import_json_obj(json_find_key(root, "data"), data_dir);
    int n_blobs = import_obj_with_filter(json_find_key(root, "blobs"), blobs_dir, safe_blob_filename);
    free(raw);
    printf("{\"ok\":true,\"restoredConfig\":%d,\"restoredColors\":%d,\"restoredData\":%d,\"restoredBlobs\":%d}\n", n_cfg, n_colors, n_data, n_blobs);
    return 0;
}

static int cmd_write_color(int argc, char **argv) {
    if (argc < 3 || !valid_slug(argv[2])) {
        fprintf(stderr, "Usage: dotz-discover write-color <slug> (JSON via stdin)\n");
        return 2;
    }
    char cfg_dir[PATH_MAX], data_dir[PATH_MAX], colors_dir[PATH_MAX], dest[PATH_MAX];
    get_state_dirs(cfg_dir, data_dir);
    if (snprintf(colors_dir, sizeof(colors_dir), "%s/colors", cfg_dir) >= (int)sizeof(colors_dir)) return 1;
    if (!mkdir_p(colors_dir)) return 1;
    if (snprintf(dest, sizeof(dest), "%s/%s.json", colors_dir, argv[2]) >= (int)sizeof(dest)) return 1;

    Buf in;
    buf_init(&in);
    char chunk[4096];
    size_t n;
    while ((n = fread(chunk, 1, sizeof(chunk), stdin)) > 0) {
        if (in.len + n > 1024u * 1024u) {
            buf_free(&in);
            fprintf(stderr, "Color JSON exceeds 1 MiB limit\n");
            return 1;
        }
        buf_append_n(&in, chunk, n);
    }
    if (!in.data || *dotz_json_skip_ws(in.data) != '{') {
        buf_free(&in);
        fprintf(stderr, "Invalid JSON object on stdin\n");
        return 1;
    }
    bool ok = write_text_file_0600(dest, in.data, in.len);
    buf_free(&in);
    if (!ok) return 1;
    printf("{\"ok\":true,\"id\":\"%s\"}\n", argv[2]);
    return 0;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "Usage: dotz-discover <themes|plugins|audit-colors|validate-manifests|audit-isolation|scaffold|export-state|import-state|write-color> ...\n");
        return 2;
    }
    if (strcmp(argv[1], "write-color") == 0) return cmd_write_color(argc, argv);
    if (strcmp(argv[1], "themes") == 0) return cmd_themes(argc, argv);
    if (strcmp(argv[1], "plugins") == 0) return cmd_plugins(argc, argv);
    if (strcmp(argv[1], "audit-colors") == 0) return cmd_audit_colors(argc, argv);
    if (strcmp(argv[1], "validate-manifests") == 0) return cmd_validate_manifests(argc, argv);
    if (strcmp(argv[1], "audit-isolation") == 0) return cmd_audit_isolation(argc, argv);
    if (strcmp(argv[1], "scaffold") == 0) return cmd_scaffold(argc, argv);
    if (strcmp(argv[1], "export-state") == 0) return cmd_export_state(argc, argv);
    if (strcmp(argv[1], "import-state") == 0) return cmd_import_state(argc, argv);
    fprintf(stderr, "Unknown subcommand: %s\n", argv[1]);
    return 2;
}
