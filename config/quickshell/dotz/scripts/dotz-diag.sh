#!/usr/bin/env bash
# dotz deep runtime diagnostic tool (read-only, zero external required deps).
# Usage:
#   ./scripts/dotz-diag.sh              # full report
#   ./scripts/dotz-diag.sh --save       # full report + save copy to /tmp
#   ./scripts/dotz-diag.sh --watch [s]  # live leak/reclaim tracker (default 5s)
#   ./scripts/dotz-diag.sh --bundle     # redacted snapshot bundle in /tmp
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(dirname "$SCRIPT_DIR")"
MODE="full"
WATCH_SEC=5
SAVE_FILE=""

case "${1:-}" in
  --watch|-w) MODE="watch"; WATCH_SEC="${2:-5}" ;;
  --save|-s)  MODE="full"; SAVE_FILE="/tmp/dotz-diag-$(date +%Y%m%d-%H%M%S).txt" ;;
  --bundle|-b) MODE="full"; SAVE_FILE="/tmp/dotz-bundle-$(date +%Y%m%d-%H%M%S).txt" ;;
  --help|-h)
    sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

# Safe numeric read helper for /proc/$PID/stat (survives spaces/parens in comm)
read_proc_ticks() {
  awk '{s=$0; sub(/^.*\) /,"",s); split(s,a," "); print a[12]+a[13]}' "/proc/$1/stat" 2>/dev/null || echo 0
}
read_cpu_total() {
  awk '/^cpu /{sum=0; for(i=2;i<=9;i++) sum+=$i; print sum; exit}' /proc/stat 2>/dev/null || echo 0
}
find_main_pid() {
  pgrep -n -x quickshell 2>/dev/null || pgrep -n -x qs 2>/dev/null || true
}

if [ "$MODE" = "watch" ]; then
  PID="$(find_main_pid)"
  [ -n "$PID" ] || { echo "ERROR: No running quickshell/qs process found." >&2; exit 1; }
  echo "Watching PID $PID every ${WATCH_SEC}s (Ctrl+C to stop)..."
  printf "%-8s | %6s | %7s | %7s | %7s | %6s | %6s | %6s | %6s | %6s | %3s | %3s\n" \
    "TIME" "CPU%" "RSS" "PSS" "ANON" "THP" "JSHEAP" "SWAP" "VRAM" "GTT" "FDS" "THR"
  prev_t="$(read_proc_ticks "$PID")"
  prev_s="$(read_cpu_total)"
  while [ -d "/proc/$PID" ]; do
    sleep "$WATCH_SEC"
    [ -d "/proc/$PID" ] || break
    cur_t="$(read_proc_ticks "$PID")"
    cur_s="$(read_cpu_total)"
    cpu="$(awk -v dt="$((cur_t-prev_t))" -v ds="$((cur_s-prev_s))" 'BEGIN{printf "%.2f", (ds>0?(dt/ds)*100:0)}')"
    prev_t="$cur_t"; prev_s="$cur_s"

    mem="$(awk 'NR>1{m[$1]=$2/1024} END{
      printf "%.1f %.1f %.1f %.1f %.1f", m["Rss:"], m["Pss:"], m["Pss_Anon:"], m["AnonHugePages:"], m["SwapPss:"]
    }' "/proc/$PID/smaps_rollup" 2>/dev/null)"
    read -r rss pss anon thp swp <<< "${mem:-0 0 0 0 0}"

    js="$(awk '/memfd:JSGCHeap/{hit=1; next} hit && /^Rss:/{print $2/1024; exit}' "/proc/$PID/smaps" 2>/dev/null)"
    js="$(printf "%.1f" "${js:-0}")"

    gpu="$(awk '
      /^drm-client-id:/{cid=$2}
      /^drm-memory-vram:/{if(cid && !(cid in v)) v[cid]=$2}
      /^drm-memory-gtt:/{if(cid && !(cid in g)) g[cid]=$2}
      END{tv=0; tg=0; for(k in v) tv+=v[k]; for(k in g) tg+=g[k]; printf "%.1f %.1f", tv/1024, tg/1024}
    ' /proc/"$PID"/fdinfo/* 2>/dev/null)"
    read -r vram gtt <<< "${gpu:-0 0}"

    fds="$(ls "/proc/$PID/fd" 2>/dev/null | wc -l)"
    thr="$(ls "/proc/$PID/task" 2>/dev/null | wc -l)"

    printf "%-8s | %5s%% | %6sM | %6sM | %6sM | %5sM | %5sM | %5sM | %5sM | %5sM | %3s | %3s\n" \
      "$(date +%H:%M:%S)" "$cpu" "$rss" "$pss" "$anon" "$thp" "$js" "$swp" "$vram" "$gtt" "$fds" "$thr"
  done
  echo "Process $PID exited."
  exit 0
fi

run_report() {
  echo "=========================================================================="
  echo "DOTZ / QUICKSHELL DEEP DIAGNOSTIC REPORT  ($(date -u '+%Y-%m-%d %H:%M:%S UTC'))"
  echo "=========================================================================="

  echo
  echo "[1] HOST & BUILD"
  distro="$(awk -F= '/^PRETTY_NAME=/{gsub(/"/,"",$2); print $2}' /etc/os-release 2>/dev/null || echo 'Linux')"
  cpu_model="$(awk -F': ' '/^model name/{print $2; exit}' /proc/cpuinfo 2>/dev/null || echo 'unknown')"
  cores="$(nproc 2>/dev/null || echo '?')"
  echo "  Distro     : $distro"
  echo "  Kernel     : $(uname -r)"
  echo "  CPU        : $cpu_model ($cores logical cores)"
  echo "  GPU        : $(lspci 2>/dev/null | grep -iE 'vga|3d|display' | sed 's/^[^:]*: //' | paste -sd ' ; ' - || echo 'unknown')"
  echo "  Compositor : Hyprland $(hyprctl version 2>/dev/null | awk 'NR==1{print $2}' || echo '(not queried)')"
  echo "  QS version : $(qs --version 2>&1 | tr '\n' ' ' || echo 'n/a')"
  if git -C "$SHELL_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    dirty="$(git -C "$SHELL_DIR" status --porcelain 2>/dev/null | wc -l)"
    echo "  dotz git   : $(git -C "$SHELL_DIR" rev-parse --short HEAD 2>/dev/null) ($(git -C "$SHELL_DIR" branch --show-current 2>/dev/null), $dirty uncommitted changes)"
  fi

  echo
  echo "[2] DOTZ / QS & COMPANION PROCESSES"
  qs_count="$(pgrep -x quickshell 2>/dev/null | wc -l)"
  [ "$qs_count" -eq 0 ] && qs_count="$(pgrep -x qs 2>/dev/null | wc -l)"
  orphans=0
  clip_watchers=0
  ps -eo pid,ppid,nlwp,etime,pcpu,rss,stat,args --sort=-rss 2>/dev/null \
    | grep -E 'quickshell|\bqs\b|__DOTZ_CLIP__|dotz-cava\.conf|taskmgr-probe|cliphist|nm-applet' \
    | grep -v grep \
    | while IFS= read -r line; do
        ppid="$(echo "$line" | awk '{print $2}')"
        tag=""
        if echo "$line" | grep -qE '__DOTZ_CLIP__|dotz-cava\.conf|taskmgr-probe' && [ "$ppid" = "1" ]; then
          tag="  <-- [ORPHAN!]"
        fi
        echo "  $line$tag"
      done || true

  # Count live flags without subshell loss
  orphans="$(ps -eo ppid,args 2>/dev/null | grep -E '__DOTZ_CLIP__|dotz-cava\.conf|taskmgr-probe' | grep -v grep | awk '$1==1{c++} END{print c+0}')"
  clip_watchers="$(ps -eo args 2>/dev/null | grep -F '__DOTZ_CLIP__' | grep -v grep | wc -l)"

  PID="$(find_main_pid)"
  if [ -z "$PID" ]; then
    echo
    echo "ERROR: No running quickshell/qs process found."
    exit 1
  fi

  echo
  echo "[3] MAIN QS PROCESS (PID $PID)"
  ps -o pid,ppid,nlwp,etime,pcpu,pmem,rss,vsz,stat,args -p "$PID" | sed 's/^/  /'
  t1="$(read_proc_ticks "$PID")"; s1="$(read_cpu_total)"
  sleep 1
  t2="$(read_proc_ticks "$PID")"; s2="$(read_cpu_total)"
  awk -v dt="$((t2-t1))" -v ds="$((s2-s1))" -v c="$cores" \
    'BEGIN{if(ds>0) printf "  Live CPU (1s): %.2f%% total  (%.2f%% of 1 core)\n", (dt/ds)*100, (dt/ds)*100*c}'
  echo "  OOM score  : $(cat "/proc/$PID/oom_score" 2>/dev/null || echo 'n/a')  (adj: $(cat "/proc/$PID/oom_score_adj" 2>/dev/null || echo 'n/a'))"
  echo "  Vol/Invol ctx switches: $(awk '/_ctxt_switches/{printf "%s=%s  ", $1, $2}' "/proc/$PID/status" 2>/dev/null)"

  echo
  echo "[4] ALLOCATOR, THP & ACTIVE PROCESS ENV"
  echo "  THP enabled: $(cat /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null || echo 'n/a')"
  echo "  THP defrag : $(cat /sys/kernel/mm/transparent_hugepage/defrag 2>/dev/null || echo 'n/a')"
  echo "  THP shmem  : $(cat /sys/kernel/mm/transparent_hugepage/shmem_enabled 2>/dev/null || echo 'n/a')"
  alloc_line="$(grep -iE 'jemalloc|tcmalloc|mimalloc' "/proc/$PID/maps" 2>/dev/null | head -n 1 || true)"
  if [ -n "$alloc_line" ]; then
    echo "  Allocator  : $(echo "$alloc_line" | awk '{print $NF}')"
  else
    echo "  Allocator  : glibc malloc (no jemalloc/tcmalloc/mimalloc mapped)"
  fi
  echo "  Tuning env (from /proc/$PID/environ):"
  tr '\0' '\n' < "/proc/$PID/environ" 2>/dev/null \
    | grep -E '^(MALLOC_|QSG_|QML_|QT_|QS_|MESA_|AMD_|RADV_|DOTZ_THEME|XCURSOR_|HYPRCURSOR_)' \
    | sort | sed 's/^/    /'

  echo
  echo "[5] SYSTEM MEMORY OVERVIEW"
  free -h | sed 's/^/  /'
  awk '/^(MemAvailable|Cached|Buffers|SwapCached|Zswap|Zswapped|Slab|SReclaimable):/{printf "  %-16s %8.1f MB\n", $1, $2/1024}' /proc/meminfo 2>/dev/null

  echo
  echo "[6] TRUE RAM BREAKDOWN (smaps_rollup)"
  awk 'NR>1 {m[$1]=$2; printf "  %-22s %8.2f MB\n", $1, $2/1024}
       END {
         if (m["Pss_Anon:"] > 0)
           printf "  %-22s %7.1f%%\n", "THP_%_of_Anon:", (m["AnonHugePages:"]/m["Pss_Anon:"])*100
       }' "/proc/$PID/smaps_rollup" 2>/dev/null

  echo
  echo "[7] VmSTATUS & PEAK (VmHWM)"
  grep -E '^(VmPeak|VmSize|VmHWM|VmRSS|RssAnon|RssFile|RssShmem|VmData|VmStk|VmSwap|Threads):' "/proc/$PID/status" 2>/dev/null | sed 's/^/  /'

  echo
  echo "[8] TOP 25 MAPPINGS (smaps)"
  echo "       RSS |      PSS | PrivDirt |    THP |   Swap | Mapping"
  awk '
    /^[0-9a-f]+-/ { m = ($6 == "" ? "[anon]" : $6) }
    /^Rss:/           { r[m]  += $2 }
    /^Pss:/           { ps[m] += $2 }
    /^Private_Dirty:/ { pd[m] += $2 }
    /^AnonHugePages:/ { h[m]  += $2 }
    /^Swap:/          { sw[m] += $2 }
    END {
      for (k in r)
        if (r[k] > 1024 || sw[k] > 1024)
          printf "  %7.1fM | %7.1fM | %7.1fM | %5.1fM | %5.1fM | %s\n",
                 r[k]/1024, ps[k]/1024, pd[k]/1024, h[k]/1024, sw[k]/1024, k
    }
  ' "/proc/$PID/smaps" 2>/dev/null | sort -rn | head -n 25

  echo
  echo "[9] HIDDEN BREAKDOWN: MEMFD / FONTS / CACHE / IMAGES"
  awk '
    /^[0-9a-f]+-/ {
      p = $6; cat = ""
      if (p ~ /^\/memfd:/)                     cat = "memfd: " p
      else if (p ~ /\.(ttf|otf|ttc|woff2?)$/i) cat = "fonts (.ttf/.otf)"
      else if (p ~ /\.(qmlc|jsc)$/)            cat = "qmlc/jsc bytecode"
      else if (p ~ /\.(png|jpg|jpeg|webp)$/i)  cat = "mapped images"
      else if (p ~ /\.so(\.[0-9]+)*$/)         cat = "shared libs (.so)"
      else if (p == "[heap]")                  cat = "[heap] glibc/malloc"
      else if (p == "")                        cat = "[anon] heap/stacks"
      else if (p ~ /deleted/)                  cat = "(deleted) mappings"
    }
    /^Rss:/           && cat != "" { r[cat] += $2 }
    /^Private_Dirty:/ && cat != "" { pd[cat] += $2 }
    END {
      for (k in r)
        if (r[k] > 0)
          printf "  %7.2fM RSS | %7.2fM PrivDirt | %s\n", r[k]/1024, pd[k]/1024, k
    }
  ' "/proc/$PID/smaps" 2>/dev/null | sort -rn

  echo
  echo "[10] FILE DESCRIPTORS"
  fd_count="$(ls "/proc/$PID/fd" 2>/dev/null | wc -l)"
  fd_limit="$(awk '/open files/{print $4}' "/proc/$PID/limits" 2>/dev/null || echo '?')"
  echo "  Open FDs   : $fd_count / $fd_limit"
  ls -l "/proc/$PID/fd" 2>/dev/null | awk 'NR>1{
    t=$NF
    if (t ~ /^socket:/) k="socket"
    else if (t ~ /^pipe:/) k="pipe"
    else if (t ~ /^anon_inode:/) k=t
    else if (t ~ /^\/dev\/dri\//) k="/dev/dri"
    else if (t ~ /^\/memfd:/) k="memfd"
    else if (t ~ /\(deleted\)/) k="(deleted)"
    else if (t ~ /^\/dev\//) k="/dev/*"
    else k="regular files"
    c[k]++
  } END { for (x in c) printf "    %-28s %d\n", x, c[x] }' | sort -k2 -rn

  echo
  echo "[11] GPU MEMORY (VRAM / GTT / DRM)"
  for card in /sys/class/drm/card*/device; do
    if [ -f "$card/mem_info_vram_total" ]; then
      cname="$(basename "$(dirname "$card")")"
      echo "  $cname (AMD DRM):"
      for f in mem_info_{vram_total,vram_used,gtt_total,gtt_used}; do
        [ -f "$card/$f" ] && printf "    %-22s %7.1f MB\n" "$f:" "$(awk '{print $1/1048576}' "$card/$f")"
      done
    fi
  done
  echo "  Per-process DRM clients (PID $PID, deduplicated):"
  declare -A seen_drm
  drm_found=0
  for f in /proc/"$PID"/fdinfo/*; do
    cid="$(awk '/^drm-client-id:/{print $2; exit}' "$f" 2>/dev/null || true)"
    [ -n "$cid" ] || continue
    [ -n "${seen_drm[$cid]:-}" ] && continue
    seen_drm[$cid]=1
    drm_found=1
    awk -v id="$cid" '
      /^drm-memory-vram:/     {v=$2}
      /^drm-memory-gtt:/      {g=$2}
      /^drm-memory-cpu:/      {c=$2}
      /^drm-engine-gfx:/      {gfx=$2" "$3}
      /^drm-resident-system:/ {rs=$2}
      /^drm-resident-local:/  {rl=$2}
      END {
        if (v || g || c)
          printf "    client %-4s | VRAM: %7.1f MB | GTT: %7.1f MB | CPU: %7.1f MB | gfx: %s\n", id, v/1024, g/1024, c/1024, (gfx?gfx:"-")
        else
          printf "    client %-4s | resident-local: %7.1f MB | resident-sys: %7.1f MB | gfx: %s\n", id, rl/1024, rs/1024, (gfx?gfx:"-")
      }
    ' "$f"
  done
  [ "$drm_found" -eq 0 ] && echo "    (no DRM fdinfo entries exposed)"
  if command -v nvidia-smi >/dev/null 2>&1; then
    echo "  NVIDIA:"
    nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader 2>/dev/null | grep -E "^$PID," | sed 's/^/    /' || true
  fi

  echo
  echo "[12] HYPRLAND LAYERS, MONITORS & VRR"
  if command -v hyprctl >/dev/null 2>&1; then
    hyprctl monitors 2>/dev/null | grep -E '^(Monitor |	[0-9]+x|	scale:|	vrr:)' | sed 's/^/  /' || true
    echo "  dotz layer surfaces:"
    hyprctl layers 2>/dev/null | grep -E 'namespace: dotz-|pid: '"$PID" -B1 | sed 's/^/    /' || echo "    (none listed)"
  else
    echo "  (hyprctl not available)"
  fi

  echo
  echo "[13] DOTZ DATA & CACHE DISK SIZES"
  for p in "$HOME/.local/share/dotz" "$HOME/.cache/dotz" "$HOME/.config/dotz" "$HOME/.cache/quickshell/qmlcache" "$HOME/.cache/qmlcache" "$HOME/.cache/mesa_shader_cache" "${XDG_RUNTIME_DIR:-/tmp}/dotz-cava.conf"; do
    [ -e "$p" ] && printf "  %-40s %s\n" "$p" "$(du -sh "$p" 2>/dev/null | awk '{print $1}')"
  done

  echo
  echo "[14] THREADS & CHILD TREE"
  echo "  Thread count: $(ls "/proc/$PID/task" 2>/dev/null | wc -l)"
  echo "  Thread names:"
  cat "/proc/$PID/task/"*/comm 2>/dev/null | sort | uniq -c | sort -rn | sed 's/^/    /'
  if command -v pstree >/dev/null 2>&1; then
    pstree -ap "$PID" | sed 's/^/  /'
  fi

  echo
  echo "[15] RECENT QUICKSHELL LOG WARNINGS / ERRORS"
  latest_log="$(ls -t "/run/user/$(id -u)/quickshell/by-id/"*/log.qslog 2>/dev/null | head -n 1 || true)"
  if [ -n "$latest_log" ] && [ -r "$latest_log" ]; then
    echo "  Log: $latest_log ($(du -h "$latest_log" | awk '{print $1}'))"
    grep_cmd() {
      if command -v strings >/dev/null 2>&1; then
        strings "$latest_log" 2>/dev/null
      else
        cat "$latest_log" 2>/dev/null
      fi
    }
    grep_cmd | grep -aiE 'warn|err|crit|fatal|built against qt|binding loop|leak|cannot' 2>/dev/null \
      | tail -n 15 | sed 's/^/    /' || echo "    (no warnings/errors)"
  else
    echo "  (no qslog found)"
  fi

  echo
  echo "[16] AUTO HEALTH FLAGS"
  pd_mb="$(awk '/^Private_Dirty:/{printf "%d", $2/1024}' "/proc/$PID/smaps_rollup" 2>/dev/null || echo 0)"
  pss_mb="$(awk '/^Pss:/{p=$2} /^SwapPss:/{s=$2} END{printf "%d", (p+s)/1024}' "/proc/$PID/smaps_rollup" 2>/dev/null || echo 0)"
  thp_mb="$(awk '/^AnonHugePages:/{printf "%d", $2/1024}' "/proc/$PID/smaps_rollup" 2>/dev/null || echo 0)"
  js_mb="$(awk '/memfd:JSGCHeap/{h=1; next} h && /^(Rss|Swap):/{s+=$2} h && /^VmFlags:/{h=0} END{printf "%d", s/1024}' "/proc/$PID/smaps" 2>/dev/null || echo 0)"
  gpu_mb=0
  seen_gpu=""
  for f in /proc/"$PID"/fdinfo/*; do
    cid="$(awk '/^drm-client-id:/{print $2; exit}' "$f" 2>/dev/null || true)"
    [ -n "$cid" ] || continue
    case " $seen_gpu " in *" $cid "*) continue ;; esac
    seen_gpu="$seen_gpu $cid"
    cm="$(awk '/^drm-memory-vram:/{v=$2} /^drm-memory-gtt:/{g=$2} END{printf "%d", (v+g)/1024}' "$f" 2>/dev/null || echo 0)"
    gpu_mb=$((gpu_mb + cm))
  done
  vol_ctx="$(awk '/^voluntary_ctxt_switches:/{print $2}' "/proc/$PID/status" 2>/dev/null || echo 0)"
  up_sec="$(ps -o etimes= -p "$PID" 2>/dev/null | tr -d ' ' || echo 1)"
  [ "${up_sec:-0}" -lt 1 ] && up_sec=1
  ctx_rate="$(awk -v v="$vol_ctx" -v s="$up_sec" 'BEGIN{printf "%.1f", v/s}')"
  echo "  Totals     : PSS+SwapPSS=${pss_mb} MB | JSGCHeap(RSS+Swap)=${js_mb} MB | GPU(VRAM+GTT)=${gpu_mb} MB | ctx=${ctx_rate}/s"
  [ "$qs_count" -gt 1 ] && echo "  [WARN] $qs_count quickshell/qs instances running!" || echo "  [OK]   Single qs instance"
  [ "$orphans" -gt 0 ] && echo "  [WARN] $orphans orphaned dotz helper process(es) (PPID=1)" || echo "  [OK]   No orphaned helper processes"
  [ "$clip_watchers" -eq 0 ] && echo "  [WARN] Clipboard watcher (__DOTZ_CLIP__) is NOT running" || echo "  [OK]   Clipboard watcher active ($clip_watchers)"
  [ "$thp_mb" -gt 64 ] && echo "  [WARN] High AnonHugePages (${thp_mb} MB) — add thp:never to MALLOC_CONF" || echo "  [OK]   Low THP (${thp_mb} MB)"
  [ "$js_mb" -gt 64 ] && echo "  [WARN] Large JS GC heap (${js_mb} MB) — possible QML/JS retention" || echo "  [OK]   Compact JS GC heap (${js_mb} MB)"
  [ "$pd_mb" -gt 300 ] && echo "  [WARN] High Private_Dirty (${pd_mb} MB) — check section [8] & [11]" || echo "  [OK]   Lean Private_Dirty (${pd_mb} MB)"
  if [ -n "$latest_log" ] && grep -qi 'built against qt' "$latest_log" 2>/dev/null; then
    echo "  [WARN] Quickshell Qt ABI mismatch detected — rebuild quickshell!"
  fi
  if command -v hyprctl >/dev/null 2>&1 && hyprctl monitors 2>/dev/null | grep -qE 'vrr: *(1|true)'; then
    echo "  [WARN] Hyprland VRR is enabled (can cause QSG continuous repaint loops)"
  fi
  echo "=========================================================================="
}

if [ -n "$SAVE_FILE" ]; then
  run_report | tee "$SAVE_FILE"
  echo "Saved to: $SAVE_FILE"
else
  run_report
fi
