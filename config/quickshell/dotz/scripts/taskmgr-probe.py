#!/usr/bin/env python3
"""Lightweight accurate Linux probe for dotz Task Manager.
Reads /proc/<pid>/stat directly (no `ps` spawn, skips self!) so TaskMgr.qml
computes true Windows-style normalized delta CPU% per PID and parent->child trees."""
import json
import os
import pwd
import re
import shutil
import subprocess
import sys
import time


def read_text(path):
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            return f.read()
    except Exception:
        return ""


def get_cpu_stat():
    txt = read_text("/proc/stat")
    total = 0
    idle = 0
    for line in txt.splitlines():
        if line.startswith("cpu "):
            # Use first 8 fields (user..steal); guest/guest_nice are already
            # counted inside user/nice by the Linux kernel.
            parts = [int(x) for x in line.split()[1:9]]
            total = sum(parts)
            idle = parts[3] + (parts[4] if len(parts) > 4 else 0)
            break
    return total, idle


def get_cpu_info():
    model = "CPU"
    mhz_vals = []
    cores = 0
    for line in read_text("/proc/cpuinfo").splitlines():
        if line.startswith("model name") and model == "CPU":
            model = line.split(":", 1)[1].strip()
        elif line.startswith("cpu MHz"):
            try:
                mhz_vals.append(float(line.split(":", 1)[1].strip()))
            except ValueError:
                pass
        elif line.startswith("processor"):
            cores += 1
    avg_ghz = round((sum(mhz_vals) / len(mhz_vals)) / 1000.0, 2) if mhz_vals else 0.0
    return model, avg_ghz, max(1, cores)


def get_mem_info():
    info = {}
    for line in read_text("/proc/meminfo").splitlines():
        parts = line.split()
        if len(parts) >= 2:
            key = parts[0].rstrip(":")
            try:
                info[key] = int(parts[1])
            except ValueError:
                pass
    total_kb = info.get("MemTotal", 0)
    avail_kb = info.get("MemAvailable", info.get("MemFree", 0))
    cached_kb = info.get("Cached", 0) + info.get("Buffers", 0)
    used_kb = max(0, total_kb - avail_kb)
    swap_total = info.get("SwapTotal", 0)
    swap_free = info.get("SwapFree", 0)
    return {
        "totalMb": round(total_kb / 1024.0, 1),
        "usedMb": round(used_kb / 1024.0, 1),
        "availMb": round(avail_kb / 1024.0, 1),
        "cachedMb": round(cached_kb / 1024.0, 1),
        "pct": round((used_kb / total_kb) * 100.0, 1) if total_kb > 0 else 0.0,
        "swapUsedMb": round(max(0, swap_total - swap_free) / 1024.0, 1),
        "swapTotalMb": round(swap_total / 1024.0, 1),
    }


def get_disk_io():
    read_sec = 0
    write_sec = 0
    io_ms = 0
    disk_count = 0
    for line in read_text("/proc/diskstats").splitlines():
        parts = line.split()
        if len(parts) < 14:
            continue
        name = parts[2]
        if re.match(r"^(loop|ram|zram)", name):
            continue
        if re.match(r"^(sd[a-z]+|nvme\d+n\d+|vd[a-z]+|mmcblk\d+)$", name):
            read_sec += int(parts[5])
            write_sec += int(parts[9])
            io_ms += int(parts[12])
            disk_count += 1
    return read_sec * 512, write_sec * 512, io_ms, max(1, disk_count)


def get_disk_usage():
    try:
        u = shutil.disk_usage("/")
        return {
            "totalGb": round(u.total / (1024 ** 3), 1),
            "usedGb": round(u.used / (1024 ** 3), 1),
            "freeGb": round(u.free / (1024 ** 3), 1),
            "pct": round((u.used / u.total) * 100.0, 1) if u.total > 0 else 0.0,
        }
    except Exception:
        return {"totalGb": 0, "usedGb": 0, "freeGb": 0, "pct": 0}


def get_net_io():
    rx = 0
    tx = 0
    best_iface = "lo"
    best_sum = -1
    for line in read_text("/proc/net/dev").splitlines()[2:]:
        if ":" not in line:
            continue
        iface, data = line.split(":", 1)
        iface = iface.strip()
        if iface == "lo" or iface.startswith(("docker", "veth", "virbr", "br-", "tun", "tap")):
            continue
        parts = data.split()
        if len(parts) < 16:
            continue
        irx = int(parts[0])
        itx = int(parts[8])
        rx += irx
        tx += itx
        if irx + itx > best_sum:
            best_sum = irx + itx
            best_iface = iface
    return rx, tx, best_iface


def get_uptime():
    raw = read_text("/proc/uptime").split()
    try:
        s = int(float(raw[0]))
    except Exception:
        s = 0
    d, rem = divmod(s, 86400)
    h, rem = divmod(rem, 3600)
    m, sec = divmod(rem, 60)
    return f"{d}:{h:02d}:{m:02d}:{sec:02d}"


def uid_to_name(uid, cache):
    if uid in cache:
        return cache[uid]
    try:
        name = pwd.getpwuid(uid).pw_name
    except KeyError:
        name = str(uid)
    cache[uid] = name
    return name


def get_processes():
    page_size = os.sysconf("SC_PAGE_SIZE")
    my_pid = os.getpid()
    procs = []
    threads_total = 0
    uid_cache = {}
    state_map = {
        "R": "Running",
        "S": "Sleeping",
        "D": "Disk sleep",
        "T": "Stopped",
        "t": "Tracing",
        "Z": "Zombie",
        "I": "Idle",
    }

    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        if pid == my_pid:
            continue  # Never show the probe itself!
        pdir = f"/proc/{pid}"
        stat_raw = read_text(f"{pdir}/stat")
        if not stat_raw:
            continue
        lpar = stat_raw.find("(")
        rpar = stat_raw.rfind(")")
        if lpar < 0 or rpar <= lpar:
            continue
        comm = stat_raw[lpar + 1 : rpar]
        rest = stat_raw[rpar + 2 :].split()
        if len(rest) < 22:
            continue
        try:
            st_ch = rest[0]
            ppid = int(rest[1])
            utime = int(rest[11])
            stime = int(rest[12])
            num_threads = int(rest[17])
            rss_pages = int(rest[21])
        except (ValueError, IndexError):
            continue

        mem_mb = round((rss_pages * page_size) / (1024.0 * 1024.0), 1)
        threads_total += num_threads
        ticks = utime + stime

        # Resolve user from directory owner (super fast stat(), zero extra file reads!)
        try:
            uid = os.stat(pdir).st_uid
            user = uid_to_name(uid, uid_cache)
        except OSError:
            user = "?"

        # Optional compact cmdline
        cmd_raw = read_text(f"{pdir}/cmdline").replace("\x00", " ").strip()
        cmd = cmd_raw[:160] if cmd_raw else comm

        procs.append({
            "pid": pid,
            "ppid": ppid,
            "name": comm,
            "user": user,
            "status": state_map.get(st_ch, st_ch),
            "ticks": ticks,
            "memMb": mem_mb,
            "threads": num_threads,
            "cmd": cmd,
        })

    return procs, threads_total


def get_startup_apps():
    seen = set()
    apps = []
    home_dir = os.path.expanduser("~/.config/autostart")
    for d in (home_dir, "/etc/xdg/autostart"):
        if not os.path.isdir(d):
            continue
        for fn in sorted(os.listdir(d)):
            if not fn.endswith(".desktop") or fn in seen:
                continue
            seen.add(fn)
            path = os.path.join(d, fn)
            txt = read_text(path)
            name = fn[:-8]
            exec_cmd = ""
            hidden = False
            for line in txt.splitlines():
                if line.startswith("Name=") and name == fn[:-8]:
                    name = line[5:].strip()
                elif line.startswith("Exec=") and not exec_cmd:
                    exec_cmd = line[5:].strip()
                elif line.startswith("Hidden=") and line[7:].strip().lower() == "true":
                    hidden = True
            apps.append({
                "file": fn,
                "path": path,
                "name": name,
                "cmd": exec_cmd[:120],
                "enabled": not hidden,
                "source": "User" if d == home_dir else "System",
            })
    return apps


def _collect_scope_services(scope):
    svcs = []
    base = ["systemctl"] + (["--user"] if scope == "user" else [])
    boot_states = {}
    try:
        uf_out = subprocess.check_output(
            base + ["list-unit-files", "--type=service", "--no-pager", "--no-legend"],
            text=True,
            errors="ignore",
            timeout=2.5,
        )
        for line in uf_out.splitlines():
            parts = line.split()
            if len(parts) >= 2:
                boot_states[parts[0]] = parts[1].capitalize()
    except Exception:
        pass
    try:
        out = subprocess.check_output(
            base + ["list-units", "--type=service", "--all", "--no-pager", "--no-legend"],
            text=True,
            errors="ignore",
            timeout=2.5,
        )
        for line in out.splitlines():
            line = line.strip()
            if not line:
                continue
            if line[0] in ("●", "*"):
                line = line[1:].strip()
            parts = line.split(None, 4)
            if len(parts) < 4:
                continue
            unit, load, active, sub = parts[0], parts[1], parts[2], parts[3]
            desc = parts[4] if len(parts) > 4 else ""
            svcs.append({
                "name": unit.replace(".service", ""),
                "unit": unit,
                "scope": scope,
                "load": load,
                "status": "Running" if active == "active" and sub == "running" else active.capitalize(),
                "sub": sub,
                "startup": boot_states.get(unit, "Static"),
                "desc": desc[:100],
            })
    except Exception:
        pass
    return svcs


def get_services():
    return _collect_scope_services("system") + _collect_scope_services("user")


def collect_snapshot(include_extras=False, static_cpu=None):
    cpu_total, cpu_idle = get_cpu_stat()
    if static_cpu is None:
        static_cpu = get_cpu_info()
    cpu_model, cpu_ghz, cpu_cores = static_cpu
    disk_r, disk_w, disk_io_ms, disk_count = get_disk_io()
    net_rx, net_tx, net_iface = get_net_io()
    procs, threads = get_processes()

    payload = {
        "cpuTotal": cpu_total,
        "cpuIdle": cpu_idle,
        "cpuModel": cpu_model,
        "cpuGhz": cpu_ghz,
        "cpuCores": cpu_cores,
        "mem": get_mem_info(),
        "diskReadBytes": disk_r,
        "diskWriteBytes": disk_w,
        "diskIoMs": disk_io_ms,
        "diskCount": disk_count,
        "diskUsage": get_disk_usage(),
        "netRxBytes": net_rx,
        "netTxBytes": net_tx,
        "netIface": net_iface,
        "uptime": get_uptime(),
        "procCount": len(procs),
        "threads": threads,
        "processes": procs,
    }
    if include_extras:
        payload["startup"] = get_startup_apps()
        payload["services"] = get_services()
    return payload


def main():
    if "--extras-only" in sys.argv:
        print(json.dumps({"startup": get_startup_apps(), "services": get_services()}, separators=(",", ":")))
        return
    include_extras = "--extras" in sys.argv
    if "--watch" in sys.argv:
        idx = sys.argv.index("--watch")
        try:
            interval = max(0.25, float(sys.argv[idx + 1])) if idx + 1 < len(sys.argv) else 1.0
        except ValueError:
            interval = 1.0
        static_cpu = get_cpu_info()
        try:
            print(json.dumps(collect_snapshot(include_extras, static_cpu), separators=(",", ":")), flush=True)
            if interval > 0.30:
                time.sleep(0.25)
                print(json.dumps(collect_snapshot(False, static_cpu), separators=(",", ":")), flush=True)
            while True:
                time.sleep(interval)
                print(json.dumps(collect_snapshot(False, static_cpu), separators=(",", ":")), flush=True)
        except BrokenPipeError:
            return
    else:
        print(json.dumps(collect_snapshot(include_extras), separators=(",", ":")))


if __name__ == "__main__":
    main()
