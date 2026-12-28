/*
 * taskmgr-probe — ultra-lightweight native C11 /proc telemetry probe for dotz Task Manager.
 * Replaces Python's ~25 MB RSS & ~60 ms startup on the live --watch polling loop!
 * Outputs the exact JSON schema consumed by services/TaskMgr.qml.
 */

#include <ctype.h>
#include <dirent.h>
#include <pwd.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <time.h>
#include <unistd.h>

typedef struct {
    uid_t uid;
    char name[64];
} UidEntry;

static UidEntry g_uid_cache[128];
static int g_uid_count = 0;

static const char *uid_to_name(uid_t uid) {
    for (int i = 0; i < g_uid_count; i++) {
        if (g_uid_cache[i].uid == uid) return g_uid_cache[i].name;
    }
    struct passwd *pw = getpwuid(uid);
    const char *nm = (pw && pw->pw_name) ? pw->pw_name : "?";
    if (g_uid_count < 128) {
        g_uid_cache[g_uid_count].uid = uid;
        snprintf(g_uid_cache[g_uid_count].name, 64, "%s", nm);
        return g_uid_cache[g_uid_count++].name;
    }
    return nm;
}

static void json_escape(const char *s, char *out, size_t out_sz) {
    size_t j = 0;
    for (size_t i = 0; s[i] && j + 6 < out_sz; i++) {
        unsigned char c = (unsigned char)s[i];
        if (c == '"' || c == '\\') { out[j++] = '\\'; out[j++] = (char)c; }
        else if (c < 0x20) { out[j++] = ' '; }
        else { out[j++] = (char)c; }
    }
    out[j] = '\0';
}

static size_t read_small(const char *path, char *buf, size_t sz) {
    FILE *f = fopen(path, "r");
    if (!f) { buf[0] = '\0'; return 0; }
    size_t n = fread(buf, 1, sz - 1, f);
    fclose(f);
    buf[n] = '\0';
    return n;
}

static void get_cpu_stat(unsigned long long *total, unsigned long long *idle) {
    char buf[512];
    *total = 0; *idle = 0;
    if (!read_small("/proc/stat", buf, sizeof(buf))) return;
    unsigned long long v[8] = {0};
    if (sscanf(buf, "cpu %llu %llu %llu %llu %llu %llu %llu %llu",
               &v[0], &v[1], &v[2], &v[3], &v[4], &v[5], &v[6], &v[7]) >= 4) {
        for (int i = 0; i < 8; i++) *total += v[i];
        *idle = v[3] + v[4];
    }
}

static void get_cpu_info(char *model, size_t msz, double *ghz, int *cores) {
    snprintf(model, msz, "CPU");
    *ghz = 0.0; *cores = 0;
    FILE *f = fopen("/proc/cpuinfo", "r");
    if (!f) { *cores = 1; return; }
    char line[512];
    double mhz_sum = 0.0;
    int mhz_n = 0;
    while (fgets(line, sizeof(line), f)) {
        if (strncmp(line, "model name", 10) == 0 && strcmp(model, "CPU") == 0) {
            char *col = strchr(line, ':');
            if (col) {
                col++;
                while (*col == ' ' || *col == '\t') col++;
                size_t l = strlen(col);
                while (l > 0 && (col[l - 1] == '\n' || col[l - 1] == ' ')) col[--l] = '\0';
                snprintf(model, msz, "%s", col);
            }
        } else if (strncmp(line, "cpu MHz", 7) == 0) {
            char *col = strchr(line, ':');
            if (col) { mhz_sum += atof(col + 1); mhz_n++; }
        } else if (strncmp(line, "processor", 9) == 0) {
            (*cores)++;
        }
    }
    fclose(f);
    if (*cores < 1) *cores = 1;
    if (mhz_n > 0) *ghz = (mhz_sum / mhz_n) / 1000.0;
}

static void get_disk_io(unsigned long long *rb, unsigned long long *wb, unsigned long long *io_ms, int *cnt) {
    *rb = 0; *wb = 0; *io_ms = 0; *cnt = 0;
    FILE *f = fopen("/proc/diskstats", "r");
    if (!f) { *cnt = 1; return; }
    char line[512], name[64];
    while (fgets(line, sizeof(line), f)) {
        unsigned long long d1, d2, rd = 0, wr = 0, ms = 0, sk;
        if (sscanf(line, "%llu %llu %63s %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu",
                   &d1, &d2, name, &sk, &sk, &rd, &sk, &sk, &sk, &wr, &sk, &sk, &ms) >= 13) {
            if (strncmp(name, "loop", 4) == 0 || strncmp(name, "ram", 3) == 0 || strncmp(name, "zram", 4) == 0) continue;
            bool is_disk = false;
            size_t len = strlen(name);
            if ((strncmp(name, "sd", 2) == 0 || strncmp(name, "vd", 2) == 0) && len == 3 && isalpha((unsigned char)name[2])) is_disk = true;
            if (strncmp(name, "nvme", 4) == 0 && strchr(name, 'p') == NULL) is_disk = true;
            if (strncmp(name, "mmcblk", 6) == 0 && strchr(name, 'p') == NULL) is_disk = true;
            if (is_disk) {
                *rb += rd * 512ULL;
                *wb += wr * 512ULL;
                *io_ms += ms;
                (*cnt)++;
            }
        }
    }
    fclose(f);
    if (*cnt < 1) *cnt = 1;
}

static void get_net_io(unsigned long long *rx, unsigned long long *tx, char *best, size_t bsz) {
    *rx = 0; *tx = 0;
    snprintf(best, bsz, "lo");
    FILE *f = fopen("/proc/net/dev", "r");
    if (!f) return;
    char line[512];
    int ln = 0;
    unsigned long long best_sum = 0;
    while (fgets(line, sizeof(line), f)) {
        if (++ln <= 2) continue;
        char *col = strchr(line, ':');
        if (!col) continue;
        *col = '\0';
        char *iface = line;
        while (*iface == ' ') iface++;
        if (strcmp(iface, "lo") == 0
            || strncmp(iface, "docker", 6) == 0
            || strncmp(iface, "veth", 4) == 0
            || strncmp(iface, "virbr", 5) == 0
            || strncmp(iface, "br-", 3) == 0
            || strncmp(iface, "tun", 3) == 0
            || strncmp(iface, "tap", 3) == 0) continue;
        unsigned long long irx = 0, itx = 0, sk;
        if (sscanf(col + 1, "%llu %llu %llu %llu %llu %llu %llu %llu %llu",
                   &irx, &sk, &sk, &sk, &sk, &sk, &sk, &sk, &itx) >= 9) {
            *rx += irx; *tx += itx;
            if (irx + itx > best_sum) {
                best_sum = irx + itx;
                snprintf(best, bsz, "%.60s", iface);
            }
        }
    }
    fclose(f);
}

static const char *status_name(char ch) {
    switch (ch) {
        case 'R': return "Running";
        case 'S': return "Sleeping";
        case 'D': return "Disk sleep";
        case 'T': return "Stopped";
        case 't': return "Tracing";
        case 'Z': return "Zombie";
        case 'I': return "Idle";
        default:  return "Sleeping";
    }
}

static void emit_snapshot(const char *cpu_model, double cpu_ghz, int cpu_cores) {
    unsigned long long cpu_total = 0, cpu_idle = 0;
    get_cpu_stat(&cpu_total, &cpu_idle);

    /* /proc/meminfo */
    long long mem_total = 0, mem_free = 0, mem_avail = -1, cached = 0, buffers = 0, sw_tot = 0, sw_free = 0;
    FILE *mf = fopen("/proc/meminfo", "r");
    if (mf) {
        char line[256], key[64];
        long long val;
        while (fgets(line, sizeof(line), mf)) {
            if (sscanf(line, "%63s %lld", key, &val) == 2) {
                if (strcmp(key, "MemTotal:") == 0) mem_total = val;
                else if (strcmp(key, "MemFree:") == 0) mem_free = val;
                else if (strcmp(key, "MemAvailable:") == 0) mem_avail = val;
                else if (strcmp(key, "Cached:") == 0) cached = val;
                else if (strcmp(key, "Buffers:") == 0) buffers = val;
                else if (strcmp(key, "SwapTotal:") == 0) sw_tot = val;
                else if (strcmp(key, "SwapFree:") == 0) sw_free = val;
            }
        }
        fclose(mf);
    }
    if (mem_avail < 0) mem_avail = mem_free;
    long long mem_used = mem_total > mem_avail ? mem_total - mem_avail : 0;
    double mem_pct = mem_total > 0 ? (mem_used * 100.0) / mem_total : 0.0;

    /* disk usage */
    struct statvfs vfs;
    double d_tot = 0, d_used = 0, d_free = 0, d_pct = 0;
    if (statvfs("/", &vfs) == 0 && vfs.f_blocks > 0) {
        double mul = (double)vfs.f_frsize / (1024.0 * 1024.0 * 1024.0);
        d_tot = vfs.f_blocks * mul;
        d_free = vfs.f_bavail * mul;
        d_used = (vfs.f_blocks - vfs.f_bfree) * mul;
        d_pct = (d_used * 100.0) / d_tot;
    }

    unsigned long long dr = 0, dw = 0, dio = 0, nrx = 0, ntx = 0;
    int dcnt = 1;
    char iface[64];
    get_disk_io(&dr, &dw, &dio, &dcnt);
    get_net_io(&nrx, &ntx, iface, sizeof(iface));

    /* uptime */
    char upbuf[64], upstr[64] = "0:00:00:00";
    if (read_small("/proc/uptime", upbuf, sizeof(upbuf))) {
        long s = (long)atof(upbuf);
        long d = s / 86400; s %= 86400;
        long h = s / 3600; s %= 3600;
        long m = s / 60; s %= 60;
        snprintf(upstr, sizeof(upstr), "%ld:%02ld:%02ld:%02ld", d, h, m, s);
    }

    char esc_model[256];
    json_escape(cpu_model, esc_model, sizeof(esc_model));

    printf("{\"cpuTotal\":%llu,\"cpuIdle\":%llu,\"cpuModel\":\"%s\",\"cpuGhz\":%.2f,\"cpuCores\":%d,"
           "\"mem\":{\"totalMb\":%.1f,\"usedMb\":%.1f,\"availMb\":%.1f,\"cachedMb\":%.1f,\"pct\":%.1f,\"swapUsedMb\":%.1f,\"swapTotalMb\":%.1f},"
           "\"diskReadBytes\":%llu,\"diskWriteBytes\":%llu,\"diskIoMs\":%llu,\"diskCount\":%d,"
           "\"diskUsage\":{\"totalGb\":%.1f,\"usedGb\":%.1f,\"freeGb\":%.1f,\"pct\":%.1f},"
           "\"netRxBytes\":%llu,\"netTxBytes\":%llu,\"netIface\":\"%s\",\"uptime\":\"%s\",",
           cpu_total, cpu_idle, esc_model, cpu_ghz, cpu_cores,
           mem_total / 1024.0, mem_used / 1024.0, mem_avail / 1024.0, (cached + buffers) / 1024.0, mem_pct,
           (sw_tot > sw_free ? sw_tot - sw_free : 0) / 1024.0, sw_tot / 1024.0,
           dr, dw, dio, dcnt,
           d_tot, d_used, d_free, d_pct,
           nrx, ntx, iface, upstr);

    /* Walk /proc/<pid> directly */
    long page_sz = sysconf(_SC_PAGESIZE);
    if (page_sz <= 0) page_sz = 4096;
    pid_t self = getpid();
    int proc_count = 0;
    long long threads_total = 0;

    fputs("\"processes\":[", stdout);
    DIR *pd = opendir("/proc");
    if (pd) {
        struct dirent *ent;
        char ppath[128], sbuf[1024], cbuf[256], esc_n[256], esc_c[512];
        while ((ent = readdir(pd)) != NULL) {
            if (!isdigit((unsigned char)ent->d_name[0])) continue;
            pid_t pid = (pid_t)atoi(ent->d_name);
            if (pid == self || pid <= 0) continue;
            snprintf(ppath, sizeof(ppath), "/proc/%d/stat", pid);
            if (!read_small(ppath, sbuf, sizeof(sbuf))) continue;
            char *lp = strchr(sbuf, '(');
            char *rp = strrchr(sbuf, ')');
            if (!lp || !rp || rp <= lp) continue;
            *rp = '\0';
            const char *comm = lp + 1;
            const char *rest = rp + 2;

            char st_ch = 'S';
            int ppid = 0;
            unsigned long long ut = 0, st = 0, sk;
            long long sk_s;
            long nthr = 1, rss = 0;
            /* Fields 16-19 (cutime, cstime, priority, nice) can be negative on Linux. */
            if (sscanf(rest, "%c %d %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %lld %lld %lld %lld %ld %llu %llu %llu %ld",
                       &st_ch, &ppid, &sk, &sk, &sk, &sk, &sk, &sk, &sk, &sk, &sk,
                       &ut, &st, &sk_s, &sk_s, &sk_s, &sk_s, &nthr, &sk, &sk, &sk, &rss) < 22) continue;

            struct stat pst;
            snprintf(ppath, sizeof(ppath), "/proc/%d", pid);
            const char *user = (stat(ppath, &pst) == 0) ? uid_to_name(pst.st_uid) : "?";

            snprintf(ppath, sizeof(ppath), "/proc/%d/cmdline", pid);
            size_t cn = read_small(ppath, cbuf, sizeof(cbuf));
            if (cn > 0) {
                for (size_t i = 0; i < cn; i++) if (cbuf[i] == '\0') cbuf[i] = ' ';
                while (cn > 0 && cbuf[cn - 1] == ' ') cbuf[--cn] = '\0';
                if (cn > 160) {
                    cn = 160;
                    while (cn > 0 && ((unsigned char)cbuf[cn] & 0xC0) == 0x80) cn--;
                    cbuf[cn] = '\0';
                }
            } else {
                snprintf(cbuf, sizeof(cbuf), "%s", comm);
            }

            json_escape(comm, esc_n, sizeof(esc_n));
            json_escape(cbuf[0] ? cbuf : comm, esc_c, sizeof(esc_c));
            double mem_mb = ((double)rss * (double)page_sz) / (1024.0 * 1024.0);
            threads_total += nthr;

            printf("%s{\"pid\":%d,\"ppid\":%d,\"name\":\"%s\",\"user\":\"%s\",\"status\":\"%s\",\"ticks\":%llu,\"memMb\":%.1f,\"threads\":%ld,\"cmd\":\"%s\"}",
                   proc_count ? "," : "", pid, ppid, esc_n, user, status_name(st_ch), ut + st, mem_mb, nthr, esc_c);
            proc_count++;
        }
        closedir(pd);
    }
    printf("],\"procCount\":%d,\"threads\":%lld}\n", proc_count, threads_total);
    fflush(stdout);
}

int main(int argc, char **argv) {
    char model[160];
    double ghz = 0.0;
    int cores = 1;
    get_cpu_info(model, sizeof(model), &ghz, &cores);

    if (argc >= 2 && strcmp(argv[1], "--watch") == 0) {
        double interval = (argc >= 3) ? atof(argv[2]) : 1.0;
        if (interval < 0.25) interval = 0.25;
        struct timespec req = { (time_t)interval, (long)((interval - (time_t)interval) * 1e9) };
        struct timespec fast = { 0, 250000000L };
        emit_snapshot(model, ghz, cores);
        if (interval > 0.30) {
            nanosleep(&fast, NULL);
            emit_snapshot(model, ghz, cores);
        }
        for (;;) {
            nanosleep(&req, NULL);
            emit_snapshot(model, ghz, cores);
        }
    }
    emit_snapshot(model, ghz, cores);
    return 0;
}
