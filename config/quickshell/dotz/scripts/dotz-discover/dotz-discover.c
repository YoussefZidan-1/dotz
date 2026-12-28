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
 */
#define _XOPEN_SOURCE 700

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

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
            if (c == 'n') c = '\n';
            else if (c == 'r') c = '\r';
            else if (c == 't') c = '\t';
            else if (c == 'b') c = '\b';
            else if (c == 'f') c = '\f';
            if (i + 1 < cap) out[i++] = c;
            val++;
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
    char json_blob[16384];
} PluginEntry;

typedef struct {
    PluginEntry *items;
    size_t len;
    size_t cap;
} PluginVec;

static void pv_push_or_replace(PluginVec *v, const PluginEntry *e) {
    for (size_t i = 0; i < v->len; i++) {
        if (strcmp(v->items[i].id, e->id) == 0) {
            v->items[i] = *e;
            return;
        }
    }
    if (v->len == v->cap) {
        size_t ncap = v->cap ? v->cap * 2 : 16;
        PluginEntry *p = realloc(v->items, ncap * sizeof(PluginEntry));
        if (!p) return;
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
                if (!path_is_inside(pdir, legacy_theme, theme_abs)) theme_abs[0] = '\0';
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
            buf_append(&eb, ",\"reserveHeight\":");
            if (has_reserve) { snprintf(abuf, sizeof(abuf), "%d", reserve_h); buf_append(&eb, abuf); }
            else buf_append(&eb, "null");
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
            buf_append(&eb, ",\"kit\":"); append_raw_or(&eb, root, "kit", "{}");
            buf_append(&eb, ",\"surfaces\":"); append_raw_or(&eb, root, "surfaces", "{}");
            buf_append(&eb, ",\"fonts\":"); append_raw_or(&eb, root, "fonts", "{}");
            buf_append(&eb, "}");

            PluginEntry pe;
            memset(&pe, 0, sizeof(pe));
            snprintf(pe.id, sizeof(pe.id), "%s", id);
            snprintf(pe.name, sizeof(pe.name), "%s", name);
            if (eb.data && eb.len < sizeof(pe.json_blob)) {
                memcpy(pe.json_blob, eb.data, eb.len + 1);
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
        buf_append(out_arr, vec.items[i].json_blob);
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

        char bg[32], surface[32], text[32], text_on_bg[32], accent[32];
        pick_col_alias(cols, "bg", NULL, "#161D3A", bg);
        pick_col_alias(cols, "surface", NULL, bg, surface);
        pick_col_alias(cols, "text", NULL, "#FFFFFF", text);
        pick_col_alias(cols, "textOnBg", NULL, text, text_on_bg);
        pick_col_alias(cols, "accent", NULL, "#2149C9", accent);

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
static void validate_subpath_map(const char *obj, const char *map_key, const char *pdir, const char *pid, int *failures) {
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
            char abs_buf[PATH_MAX];
            if (!path_is_inside(pdir, rel, abs_buf)) {
                fprintf(stderr, "FAIL %s: %s.%s path '%s' missing or escapes plugin dir\n", pid, map_key, kname, rel);
                (*failures)++;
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
                char pid[128] = {0}, name[128] = {0}, entry[256] = {0}, status[32] = {0};
                if (!json_get_str(root, "id", pid, sizeof(pid)) || !pid[0]) {
                    fprintf(stderr, "FAIL %s: missing required 'id'\n", mpath);
                    failures++;
                    snprintf(pid, sizeof(pid), "%.127s", de->d_name);
                }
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
                validate_subpath_map(root, "kit", pdir, pid, &failures);
                validate_subpath_map(root, "surfaces", pdir, pid, &failures);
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

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "Usage: dotz-discover <themes|plugins|audit-colors|validate-manifests> ...\n");
        return 2;
    }
    if (strcmp(argv[1], "themes") == 0) return cmd_themes(argc, argv);
    if (strcmp(argv[1], "plugins") == 0) return cmd_plugins(argc, argv);
    if (strcmp(argv[1], "audit-colors") == 0) return cmd_audit_colors(argc, argv);
    if (strcmp(argv[1], "validate-manifests") == 0) return cmd_validate_manifests(argc, argv);
    fprintf(stderr, "Unknown subcommand: %s\n", argv[1]);
    return 2;
}
