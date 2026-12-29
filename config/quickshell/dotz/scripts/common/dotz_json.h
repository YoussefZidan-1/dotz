/*
 * dotz_json.h — Shared pure-C11 JSON escape, UTF-8 / \uXXXX decode, and skip helpers.
 * Header-only, zero external deps, compiles cleanly under -std=c11 -Wall -Wextra -Werror -Wpedantic.
 */
#ifndef DOTZ_JSON_H
#define DOTZ_JSON_H

#include <ctype.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

static inline int dotz_hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static inline bool dotz_parse_u4(const char *s, unsigned int *out) {
    unsigned int v = 0;
    for (int i = 0; i < 4; i++) {
        if (!s[i]) return false;
        int h = dotz_hex_val(s[i]);
        if (h < 0) return false;
        v = (v << 4) | (unsigned int)h;
    }
    *out = v;
    return true;
}

static inline size_t dotz_append_utf8(char *out, size_t pos, size_t outsz, unsigned int cp) {
    if (cp <= 0x7Fu) {
        if (pos + 1 < outsz) out[pos++] = (char)cp;
    } else if (cp <= 0x7FFu) {
        if (pos + 2 < outsz) {
            out[pos++] = (char)(0xC0u | (cp >> 6));
            out[pos++] = (char)(0x80u | (cp & 0x3Fu));
        }
    } else if (cp <= 0xFFFFu) {
        if (pos + 3 < outsz) {
            out[pos++] = (char)(0xE0u | (cp >> 12));
            out[pos++] = (char)(0x80u | ((cp >> 6) & 0x3Fu));
            out[pos++] = (char)(0x80u | (cp & 0x3Fu));
        }
    } else if (cp <= 0x10FFFFu) {
        if (pos + 4 < outsz) {
            out[pos++] = (char)(0xF0u | (cp >> 18));
            out[pos++] = (char)(0x80u | ((cp >> 12) & 0x3Fu));
            out[pos++] = (char)(0x80u | ((cp >> 6) & 0x3Fu));
            out[pos++] = (char)(0x80u | (cp & 0x3Fu));
        }
    }
    return pos;
}

static inline const char *dotz_json_skip_ws(const char *p) {
    while (p && (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n')) p++;
    return p;
}

static inline const char *dotz_json_skip_str(const char *p) {
    if (!p || *p != '"') return p;
    p++;
    while (*p) {
        if (*p == '\\' && p[1]) { p += 2; continue; }
        if (*p == '"') return p + 1;
        p++;
    }
    return p;
}

/* Decode a JSON string literal starting at `val` (must point to '"').
 * Supports standard escapes and \uXXXX including UTF-16 surrogate pairs. */
static inline bool dotz_json_parse_str(const char *val, char *out, size_t outsz, const char **end_out) {
    if (!val || *val != '"' || !out || outsz == 0) return false;
    const char *v = val + 1;
    size_t i = 0;
    while (*v && *v != '"') {
        if (*v == '\\' && v[1]) {
            v++;
            switch (*v) {
                case 'n':  if (i + 1 < outsz) out[i++] = '\n'; v++; continue;
                case 'r':  if (i + 1 < outsz) out[i++] = '\r'; v++; continue;
                case 't':  if (i + 1 < outsz) out[i++] = '\t'; v++; continue;
                case 'b':  if (i + 1 < outsz) out[i++] = '\b'; v++; continue;
                case 'f':  if (i + 1 < outsz) out[i++] = '\f'; v++; continue;
                case '\\': if (i + 1 < outsz) out[i++] = '\\'; v++; continue;
                case '"':  if (i + 1 < outsz) out[i++] = '"';  v++; continue;
                case '/':  if (i + 1 < outsz) out[i++] = '/';  v++; continue;
                case 'u': {
                    unsigned int cp = 0;
                    if (dotz_parse_u4(v + 1, &cp)) {
                        v += 5;
                        if (cp >= 0xD800u && cp <= 0xDBFFu && v[0] == '\\' && v[1] == 'u') {
                            unsigned int lo = 0;
                            if (dotz_parse_u4(v + 2, &lo) && lo >= 0xDC00u && lo <= 0xDFFFu) {
                                cp = 0x10000u + (((cp - 0xD800u) << 10) | (lo - 0xDC00u));
                                v += 6;
                            }
                        }
                        i = dotz_append_utf8(out, i, outsz, cp);
                        continue;
                    }
                    if (i + 1 < outsz) out[i++] = *v;
                    v++;
                    continue;
                }
                default:
                    if (i + 1 < outsz) out[i++] = *v;
                    v++;
                    continue;
            }
        }
        if (i + 1 < outsz) out[i++] = *v;
        v++;
    }
    out[i] = '\0';
    if (*v != '"') return false;
    if (end_out) *end_out = v + 1;
    return true;
}

static inline void dotz_json_escape_buf(const char *src, char *dst, size_t dstsz) {
    if (!dst || dstsz == 0) return;
    size_t i = 0;
    const unsigned char *p = (const unsigned char *)(src ? src : "");
    while (*p && i + 1 < dstsz) {
        unsigned char c = *p++;
        if (c == '"' || c == '\\') {
            if (i + 2 >= dstsz) break;
            dst[i++] = '\\';
            dst[i++] = (char)c;
        } else if (c == '\n') {
            if (i + 2 >= dstsz) break;
            dst[i++] = '\\'; dst[i++] = 'n';
        } else if (c == '\r') {
            if (i + 2 >= dstsz) break;
            dst[i++] = '\\'; dst[i++] = 'r';
        } else if (c == '\t') {
            if (i + 2 >= dstsz) break;
            dst[i++] = '\\'; dst[i++] = 't';
        } else if (c < 0x20u) {
            if (i + 6 >= dstsz) break;
            static const char hx[] = "0123456789abcdef";
            dst[i++] = '\\'; dst[i++] = 'u'; dst[i++] = '0'; dst[i++] = '0';
            dst[i++] = hx[(c >> 4) & 0xFu];
            dst[i++] = hx[c & 0xFu];
        } else {
            dst[i++] = (char)c;
        }
    }
    dst[i] = '\0';
}

static inline void dotz_json_fprint_escaped(FILE *fp, const char *src, size_t len) {
    static const char hx[] = "0123456789abcdef";
    fputc('"', fp);
    for (size_t i = 0; i < len; i++) {
        unsigned char c = (unsigned char)src[i];
        switch (c) {
            case '"':  fputs("\\\"", fp); break;
            case '\\': fputs("\\\\", fp); break;
            case '\b': fputs("\\b", fp);  break;
            case '\f': fputs("\\f", fp);  break;
            case '\n': fputs("\\n", fp);  break;
            case '\r': fputs("\\r", fp);  break;
            case '\t': fputs("\\t", fp);  break;
            default:
                if (c < 0x20u) {
                    fputs("\\u00", fp);
                    fputc(hx[(c >> 4) & 0xFu], fp);
                    fputc(hx[c & 0xFu], fp);
                } else {
                    fputc((int)c, fp);
                }
                break;
        }
    }
    fputc('"', fp);
}

#endif /* DOTZ_JSON_H */
