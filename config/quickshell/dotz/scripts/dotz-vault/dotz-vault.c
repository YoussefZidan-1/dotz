/*
 * dotz-vault: Native C11 authenticated encryption helper for dotz Favorites Vault.
 *
 * Uses libsodium:
 *   - KDF:    Argon2id13 (OPSLIMIT_INTERACTIVE, MEMLIMIT_INTERACTIVE = 64 MiB)
 *   - Cipher: XChaCha20-Poly1305-IETF (256-bit key, 192-bit random nonce, 128-bit MAC)
 *   - CSPRNG: randombytes_buf() (kernel entropy)
 *
 * Security invariants:
 *   - Passwords, keys, and plaintexts are read strictly from stdin (never argv/environ).
 *   - All sensitive buffers are wiped with sodium_memzero() before exit.
 *
 * Subcommands:
 *   dotz-vault status
 *   dotz-vault encrypt   (stdin JSON: {"password":"...","plaintext":"..."})
 *   dotz-vault decrypt   (stdin JSON: {"password":"...","salt":"<hex>","nonce":"<hex>","cipher":"<hex>","ops":N,"mem":N})
 */
#include <sodium.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_STDIN_BYTES (4 * 1024 * 1024)

static char *read_stdin_all(size_t *out_len) {
    size_t cap = 4096, len = 0;
    char *buf = malloc(cap);
    if (!buf) return NULL;
    size_t n;
    while ((n = fread(buf + len, 1, cap - len - 1, stdin)) > 0) {
        len += n;
        if (len + 1 >= cap) {
            if (cap >= MAX_STDIN_BYTES) {
                sodium_memzero(buf, len);
                free(buf);
                return NULL;
            }
            size_t ncap = cap * 2;
            if (ncap > MAX_STDIN_BYTES) ncap = MAX_STDIN_BYTES;
            char *nb = malloc(ncap);
            if (!nb) {
                sodium_memzero(buf, len);
                free(buf);
                return NULL;
            }
            memcpy(nb, buf, len);
            sodium_memzero(buf, len);
            free(buf);
            buf = nb;
            cap = ncap;
        }
    }
    buf[len] = '\0';
    if (out_len) *out_len = len;
    return buf;
}

static const char *skip_ws(const char *p) {
    while (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r') p++;
    return p;
}

static const char *skip_json_string(const char *p) {
    if (*p != '"') return p;
    p++;
    while (*p) {
        if (*p == '\\' && p[1]) { p += 2; continue; }
        if (*p == '"') return p + 1;
        p++;
    }
    return p;
}

static const char *find_top_key(const char *json, const char *key) {
    size_t klen = strlen(key);
    int depth = 0;
    const char *p = json;
    while (*p) {
        char c = *p;
        if (c == '{' || c == '[') { depth++; p++; continue; }
        if (c == '}' || c == ']') { if (depth > 0) depth--; p++; continue; }
        if (c == '"') {
            const char *start = p + 1;
            const char *end = skip_json_string(p);
            const char *after = skip_ws(end);
            if (depth == 1 && *after == ':') {
                size_t slen = (end > start && *(end - 1) == '"') ? (size_t)(end - 1 - start) : 0;
                if (slen == klen && strncmp(start, key, klen) == 0) {
                    return skip_ws(after + 1);
                }
            }
            p = end;
            continue;
        }
        p++;
    }
    return NULL;
}

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
    if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
    return -1;
}

static bool append_byte(unsigned char **buf, size_t *len, size_t *cap, unsigned char b) {
    if (*len + 1 >= *cap) {
        size_t ncap = (*cap == 0) ? 256 : (*cap * 2);
        unsigned char *nb = malloc(ncap);
        if (!nb) return false;
        if (*buf && *len > 0) memcpy(nb, *buf, *len);
        if (*buf) {
            sodium_memzero(*buf, *len);
            free(*buf);
        }
        *buf = nb;
        *cap = ncap;
    }
    (*buf)[(*len)++] = b;
    return true;
}

static bool append_utf8(unsigned char **buf, size_t *len, size_t *cap, uint32_t cp) {
    if (cp <= 0x7F) return append_byte(buf, len, cap, (unsigned char)cp);
    if (cp <= 0x7FF) {
        return append_byte(buf, len, cap, (unsigned char)(0xC0 | (cp >> 6))) &&
               append_byte(buf, len, cap, (unsigned char)(0x80 | (cp & 0x3F)));
    }
    if (cp <= 0xFFFF) {
        return append_byte(buf, len, cap, (unsigned char)(0xE0 | (cp >> 12))) &&
               append_byte(buf, len, cap, (unsigned char)(0x80 | ((cp >> 6) & 0x3F))) &&
               append_byte(buf, len, cap, (unsigned char)(0x80 | (cp & 0x3F)));
    }
    if (cp <= 0x10FFFF) {
        return append_byte(buf, len, cap, (unsigned char)(0xF0 | (cp >> 18))) &&
               append_byte(buf, len, cap, (unsigned char)(0x80 | ((cp >> 12) & 0x3F))) &&
               append_byte(buf, len, cap, (unsigned char)(0x80 | ((cp >> 6) & 0x3F))) &&
               append_byte(buf, len, cap, (unsigned char)(0x80 | (cp & 0x3F)));
    }
    return false;
}

static bool parse_hex4(const char *p, uint32_t *out) {
    uint32_t v = 0;
    for (int i = 0; i < 4; i++) {
        int h = hex_val(p[i]);
        if (h < 0) return false;
        v = (v << 4) | (uint32_t)h;
    }
    *out = v;
    return true;
}

static unsigned char *json_get_str_alloc(const char *json, const char *key, size_t *out_len) {
    const char *v = find_top_key(json, key);
    if (!v || *v != '"') return NULL;
    v++;
    unsigned char *out = NULL;
    size_t len = 0, cap = 0;
    if (!append_byte(&out, &len, &cap, 0)) return NULL;
    len = 0;

    while (*v && *v != '"') {
        if (*v == '\\') {
            v++;
            if (!*v) goto fail;
            switch (*v) {
                case '"': case '\\': case '/':
                    if (!append_byte(&out, &len, &cap, (unsigned char)*v)) goto fail;
                    v++;
                    break;
                case 'b': if (!append_byte(&out, &len, &cap, '\b')) goto fail; v++; break;
                case 'f': if (!append_byte(&out, &len, &cap, '\f')) goto fail; v++; break;
                case 'n': if (!append_byte(&out, &len, &cap, '\n')) goto fail; v++; break;
                case 'r': if (!append_byte(&out, &len, &cap, '\r')) goto fail; v++; break;
                case 't': if (!append_byte(&out, &len, &cap, '\t')) goto fail; v++; break;
                case 'u': {
                    uint32_t cp = 0;
                    if (!parse_hex4(v + 1, &cp)) goto fail;
                    v += 5;
                    if (cp >= 0xD800 && cp <= 0xDBFF && v[0] == '\\' && v[1] == 'u') {
                        uint32_t low = 0;
                        if (parse_hex4(v + 2, &low) && low >= 0xDC00 && low <= 0xDFFF) {
                            cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                            v += 6;
                        }
                    }
                    if (!append_utf8(&out, &len, &cap, cp)) goto fail;
                    break;
                }
                default: goto fail;
            }
        } else {
            if (!append_byte(&out, &len, &cap, (unsigned char)*v)) goto fail;
            v++;
        }
    }
    if (*v != '"') goto fail;
    out[len] = '\0';
    if (out_len) *out_len = len;
    return out;
fail:
    if (out) {
        sodium_memzero(out, len);
        free(out);
    }
    return NULL;
}

static unsigned long long json_get_u64(const char *json, const char *key, unsigned long long fb) {
    const char *v = find_top_key(json, key);
    if (!v) return fb;
    char *end = NULL;
    unsigned long long val = strtoull(v, &end, 10);
    return (end == v) ? fb : val;
}

static void print_json_str(const unsigned char *s, size_t len) {
    putchar('"');
    for (size_t i = 0; i < len; i++) {
        unsigned char c = s[i];
        switch (c) {
            case '"':  fputs("\\\"", stdout); break;
            case '\\': fputs("\\\\", stdout); break;
            case '\b': fputs("\\b", stdout); break;
            case '\f': fputs("\\f", stdout); break;
            case '\n': fputs("\\n", stdout); break;
            case '\r': fputs("\\r", stdout); break;
            case '\t': fputs("\\t", stdout); break;
            default:
                if (c < 0x20) printf("\\u%04x", (unsigned int)c);
                else putchar((int)c);
                break;
        }
    }
    putchar('"');
}

static void print_hex(const unsigned char *buf, size_t len) {
    static const char hex[] = "0123456789abcdef";
    for (size_t i = 0; i < len; i++) {
        putchar(hex[(buf[i] >> 4) & 0x0F]);
        putchar(hex[buf[i] & 0x0F]);
    }
}

static int cmd_encrypt(void) {
    size_t jlen = 0;
    char *json = read_stdin_all(&jlen);
    if (!json) {
        puts("{\"ok\":false,\"error\":\"read_failed\"}");
        return 1;
    }

    size_t pw_len = 0, pt_len = 0;
    unsigned char *pw = json_get_str_alloc(json, "password", &pw_len);
    unsigned char *pt = json_get_str_alloc(json, "plaintext", &pt_len);
    sodium_memzero(json, jlen);
    free(json);

    if (!pw || pw_len == 0 || !pt) {
        if (pw) { sodium_memzero(pw, pw_len); free(pw); }
        if (pt) { sodium_memzero(pt, pt_len); free(pt); }
        puts("{\"ok\":false,\"error\":\"invalid_input\"}");
        return 1;
    }

    unsigned char salt[crypto_pwhash_SALTBYTES];
    unsigned char key[crypto_aead_xchacha20poly1305_ietf_KEYBYTES];
    unsigned char nonce[crypto_aead_xchacha20poly1305_ietf_NPUBBYTES];
    randombytes_buf(salt, sizeof(salt));
    randombytes_buf(nonce, sizeof(nonce));

    unsigned long long ops = crypto_pwhash_OPSLIMIT_INTERACTIVE;
    size_t mem = crypto_pwhash_MEMLIMIT_INTERACTIVE;

    if (crypto_pwhash(key, sizeof(key), (const char *)pw, pw_len, salt,
                      ops, mem, crypto_pwhash_ALG_ARGON2ID13) != 0) {
        sodium_memzero(pw, pw_len); free(pw);
        sodium_memzero(pt, pt_len); free(pt);
        sodium_memzero(key, sizeof(key));
        puts("{\"ok\":false,\"error\":\"kdf_failed\"}");
        return 1;
    }

    size_t ct_cap = pt_len + crypto_aead_xchacha20poly1305_ietf_ABYTES;
    unsigned char *ct = malloc(ct_cap > 0 ? ct_cap : 1);
    if (!ct) {
        sodium_memzero(pw, pw_len); free(pw);
        sodium_memzero(pt, pt_len); free(pt);
        sodium_memzero(key, sizeof(key));
        puts("{\"ok\":false,\"error\":\"oom\"}");
        return 1;
    }
    unsigned long long ct_len = 0;
    crypto_aead_xchacha20poly1305_ietf_encrypt(
        ct, &ct_len, pt, pt_len, NULL, 0, NULL, nonce, key
    );

    fputs("{\"ok\":true,\"v\":2,\"alg\":\"argon2id+xchacha20poly1305\",\"salt\":\"", stdout);
    print_hex(salt, sizeof(salt));
    fputs("\",\"nonce\":\"", stdout);
    print_hex(nonce, sizeof(nonce));
    fputs("\",\"cipher\":\"", stdout);
    print_hex(ct, (size_t)ct_len);
    printf("\",\"ops\":%llu,\"mem\":%zu}\n", ops, mem);

    sodium_memzero(pw, pw_len); free(pw);
    sodium_memzero(pt, pt_len); free(pt);
    sodium_memzero(key, sizeof(key));
    sodium_memzero(ct, (size_t)ct_len); free(ct);
    return 0;
}

static int cmd_decrypt(void) {
    size_t jlen = 0;
    char *json = read_stdin_all(&jlen);
    if (!json) {
        puts("{\"ok\":false,\"error\":\"read_failed\"}");
        return 1;
    }

    size_t pw_len = 0, s_len = 0, n_len = 0, c_len = 0;
    unsigned char *pw = json_get_str_alloc(json, "password", &pw_len);
    unsigned char *salt_hex = json_get_str_alloc(json, "salt", &s_len);
    unsigned char *nonce_hex = json_get_str_alloc(json, "nonce", &n_len);
    unsigned char *cipher_hex = json_get_str_alloc(json, "cipher", &c_len);
    unsigned long long ops = json_get_u64(json, "ops", crypto_pwhash_OPSLIMIT_INTERACTIVE);
    size_t mem = (size_t)json_get_u64(json, "mem", crypto_pwhash_MEMLIMIT_INTERACTIVE);
    sodium_memzero(json, jlen);
    free(json);

    /* Guard against abusive KDF params from tampered vault files */
    if (ops < crypto_pwhash_OPSLIMIT_MIN || ops > crypto_pwhash_OPSLIMIT_SENSITIVE ||
        mem < crypto_pwhash_MEMLIMIT_MIN || mem > crypto_pwhash_MEMLIMIT_SENSITIVE) {
        goto bad_input;
    }
    if (!pw || pw_len == 0 || !salt_hex || !nonce_hex || !cipher_hex) goto bad_input;

    unsigned char salt[crypto_pwhash_SALTBYTES];
    unsigned char nonce[crypto_aead_xchacha20poly1305_ietf_NPUBBYTES];
    size_t out_s = 0, out_n = 0, out_c = 0;
    if (sodium_hex2bin(salt, sizeof(salt), (const char *)salt_hex, s_len, NULL, &out_s, NULL) != 0 ||
        out_s != sizeof(salt)) goto bad_input;
    if (sodium_hex2bin(nonce, sizeof(nonce), (const char *)nonce_hex, n_len, NULL, &out_n, NULL) != 0 ||
        out_n != sizeof(nonce)) goto bad_input;

    size_t ct_cap = c_len / 2 + 1;
    unsigned char *ct = malloc(ct_cap);
    if (!ct) goto bad_input;
    if (sodium_hex2bin(ct, ct_cap, (const char *)cipher_hex, c_len, NULL, &out_c, NULL) != 0 ||
        out_c < crypto_aead_xchacha20poly1305_ietf_ABYTES) {
        free(ct);
        goto bad_input;
    }

    unsigned char key[crypto_aead_xchacha20poly1305_ietf_KEYBYTES];
    if (crypto_pwhash(key, sizeof(key), (const char *)pw, pw_len, salt,
                      ops, mem, crypto_pwhash_ALG_ARGON2ID13) != 0) {
        sodium_memzero(key, sizeof(key));
        free(ct);
        goto bad_input;
    }

    size_t pt_cap = out_c - crypto_aead_xchacha20poly1305_ietf_ABYTES;
    unsigned char *pt = malloc(pt_cap > 0 ? pt_cap : 1);
    if (!pt) {
        sodium_memzero(key, sizeof(key));
        free(ct);
        goto bad_input;
    }
    unsigned long long pt_len = 0;
    int rc = crypto_aead_xchacha20poly1305_ietf_decrypt(
        pt, &pt_len, NULL, ct, out_c, NULL, 0, nonce, key
    );

    sodium_memzero(pw, pw_len); free(pw);
    sodium_memzero(salt_hex, s_len); free(salt_hex);
    sodium_memzero(nonce_hex, n_len); free(nonce_hex);
    sodium_memzero(cipher_hex, c_len); free(cipher_hex);
    sodium_memzero(key, sizeof(key));
    sodium_memzero(ct, out_c); free(ct);

    if (rc != 0) {
        sodium_memzero(pt, pt_cap); free(pt);
        puts("{\"ok\":false,\"error\":\"auth_failed\"}");
        return 1;
    }

    fputs("{\"ok\":true,\"plaintext\":", stdout);
    print_json_str(pt, (size_t)pt_len);
    puts("}");
    sodium_memzero(pt, (size_t)pt_len); free(pt);
    return 0;

bad_input:
    if (pw) { sodium_memzero(pw, pw_len); free(pw); }
    if (salt_hex) { sodium_memzero(salt_hex, s_len); free(salt_hex); }
    if (nonce_hex) { sodium_memzero(nonce_hex, n_len); free(nonce_hex); }
    if (cipher_hex) { sodium_memzero(cipher_hex, c_len); free(cipher_hex); }
    puts("{\"ok\":false,\"error\":\"invalid_input\"}");
    return 1;
}

int main(int argc, char **argv) {
    if (sodium_init() < 0) {
        puts("{\"ok\":false,\"error\":\"sodium_init_failed\"}");
        return 1;
    }
    if (argc < 2) {
        fprintf(stderr, "usage: dotz-vault <status|encrypt|decrypt>\n");
        return 2;
    }
    if (strcmp(argv[1], "status") == 0) {
        puts("{\"ok\":true,\"alg\":\"argon2id+xchacha20poly1305\",\"v\":2,\"kdf\":\"argon2id13\"}");
        return 0;
    }
    if (strcmp(argv[1], "encrypt") == 0) return cmd_encrypt();
    if (strcmp(argv[1], "decrypt") == 0) return cmd_decrypt();
    fprintf(stderr, "usage: dotz-vault <status|encrypt|decrypt>\n");
    return 2;
}
