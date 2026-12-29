#!/usr/bin/env sh
# Lossless PNG screenshot & gpu-screen-recorder wrapper for dotz.
# Modes: region | screen | window | record-toggle [fps] [audio:none|output|both] [backend:screen|portal] | record-pause | record-status | delete <path> | reveal <path>
set -eu
exec < /dev/null

mode="${1:-region}"
pic_dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
vid_dir="${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings"
rt_dir="${XDG_RUNTIME_DIR:-/tmp}"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/dotz"
pid_file="$rt_dir/dotz-recorder.pid"
paused_file="$rt_dir/dotz-recorder.paused"
path_file="$rt_dir/dotz-recorder.path"
token_file="$state_dir/gsr-portal.token"
stamp="$(date +%Y-%m-%d_%H-%M-%S)"

json_esc() {
    printf '%s' "$1" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read())[1:-1], end="")' 2>/dev/null \
        || printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr -d '\000-\037'
}

case "$mode" in
    region)
        mkdir -p "$pic_dir"
        out="$pic_dir/shot-$stamp.png"
        geom="$(slurp -d < /dev/null 2>/dev/null || true)"
        [ -n "$geom" ] || { echo '{"ok":false,"cancelled":true}'; exit 0; }
        grim -g "$geom" "$out"
        wl-copy --type image/png < "$out" 2>/dev/null || true
        printf '{"ok":true,"mode":"region","path":"%s"}\n' "$(json_esc "$out")"
        ;;
    screen)
        mkdir -p "$pic_dir"
        out="$pic_dir/shot-$stamp.png"
        grim "$out"
        wl-copy --type image/png < "$out" 2>/dev/null || true
        printf '{"ok":true,"mode":"screen","path":"%s"}\n' "$(json_esc "$out")"
        ;;
    window)
        command -v jq >/dev/null 2>&1 || { echo '{"ok":false,"error":"jq_missing"}'; exit 1; }
        mkdir -p "$pic_dir"
        out="$pic_dir/shot-$stamp.png"
        geom="$(hyprctl -j activewindow 2>/dev/null | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' 2>/dev/null || true)"
        [ -n "$geom" ] && [ "$geom" != "null,null nullxnull" ] || { echo '{"ok":false,"error":"no_active_window"}'; exit 1; }
        grim -g "$geom" "$out"
        wl-copy --type image/png < "$out" 2>/dev/null || true
        printf '{"ok":true,"mode":"window","path":"%s"}\n' "$(json_esc "$out")"
        ;;
    record-status)
        if [ -f "$pid_file" ]; then
            rpid="$(cat "$pid_file" 2>/dev/null || true)"
            if [ -n "$rpid" ] && kill -0 "$rpid" 2>/dev/null; then
                is_paused="false"
                [ -f "$paused_file" ] && is_paused="true"
                rpath="$(cat "$path_file" 2>/dev/null || true)"
                started_ts="$(stat -c %Y "$pid_file" 2>/dev/null || echo 0)"
                now_ts="$(date +%s)"
                elapsed=0
                if [ "$started_ts" -gt 0 ] 2>/dev/null && [ "$now_ts" -ge "$started_ts" ] 2>/dev/null; then
                    elapsed=$((now_ts - started_ts))
                fi
                printf '{"ok":true,"recording":true,"paused":%s,"elapsedSec":%d,"path":"%s"}\n' "$is_paused" "$elapsed" "$(json_esc "$rpath")"
                exit 0
            fi
            rm -f "$pid_file" "$paused_file" "$path_file"
        fi
        echo '{"ok":true,"recording":false,"paused":false,"path":""}'
        ;;
    record-pause)
        if [ -f "$pid_file" ]; then
            rpid="$(cat "$pid_file" 2>/dev/null || true)"
            if [ -n "$rpid" ] && kill -0 "$rpid" 2>/dev/null; then
                kill -USR2 "$rpid" 2>/dev/null || true
                if [ -f "$paused_file" ]; then
                    rm -f "$paused_file"
                    echo '{"ok":true,"recording":true,"paused":false}'
                else
                    : > "$paused_file"
                    echo '{"ok":true,"recording":true,"paused":true}'
                fi
                exit 0
            fi
            rm -f "$pid_file" "$paused_file" "$path_file"
        fi
        echo '{"ok":false,"error":"not_recording"}'
        ;;
    record-toggle)
        if [ -f "$pid_file" ]; then
            rpid="$(cat "$pid_file" 2>/dev/null || true)"
            saved_path="$(cat "$path_file" 2>/dev/null || true)"
            if [ -n "$rpid" ] && kill -0 "$rpid" 2>/dev/null; then
                # Unpause before INT so gpu-screen-recorder finalizes the container cleanly
                if [ -f "$paused_file" ]; then
                    kill -USR2 "$rpid" 2>/dev/null || true
                    sleep 0.1
                fi
                kill -INT "$rpid" 2>/dev/null || true
                i=0
                while kill -0 "$rpid" 2>/dev/null && [ "$i" -lt 40 ]; do
                    sleep 0.1
                    i=$((i + 1))
                done
                rm -f "$pid_file" "$paused_file" "$path_file"
                printf '{"ok":true,"recording":false,"path":"%s"}\n' "$(json_esc "$saved_path")"
                exit 0
            fi
            rm -f "$pid_file" "$paused_file" "$path_file"
        fi
        command -v gpu-screen-recorder >/dev/null 2>&1 || { echo '{"ok":false,"error":"gsr_missing"}'; exit 1; }
        fps="${2:-60}"
        audio="${3:-output}"
        backend="${4:-screen}"
        case "$fps" in 30|60) ;; *) fps="60" ;; esac
        case "$backend" in portal|screen) ;; *) backend="screen" ;; esac
        mkdir -p "$vid_dir" "$state_dir"
        out="$vid_dir/rec-$stamp.mp4"
        if [ "$backend" = "portal" ]; then
            case "$audio" in
                none)
                    gpu-screen-recorder -w portal -restore-portal-session yes -portal-session-token-filepath "$token_file" -f "$fps" -o "$out" >/dev/null 2>&1 &
                    ;;
                both)
                    gpu-screen-recorder -w portal -restore-portal-session yes -portal-session-token-filepath "$token_file" -f "$fps" -a "default_output|default_input" -o "$out" >/dev/null 2>&1 &
                    ;;
                *)
                    gpu-screen-recorder -w portal -restore-portal-session yes -portal-session-token-filepath "$token_file" -f "$fps" -a default_output -o "$out" >/dev/null 2>&1 &
                    ;;
            esac
        else
            case "$audio" in
                none)
                    gpu-screen-recorder -w screen -f "$fps" -o "$out" >/dev/null 2>&1 &
                    ;;
                both)
                    gpu-screen-recorder -w screen -f "$fps" -a "default_output|default_input" -o "$out" >/dev/null 2>&1 &
                    ;;
                *)
                    gpu-screen-recorder -w screen -f "$fps" -a default_output -o "$out" >/dev/null 2>&1 &
                    ;;
            esac
        fi
        rpid="$!"
        sleep 0.35
        if ! kill -0 "$rpid" 2>/dev/null; then
            echo '{"ok":false,"error":"gsr_failed"}'
            exit 1
        fi
        rm -f "$paused_file"
        echo "$rpid" > "$pid_file"
        printf '%s' "$out" > "$path_file"
        printf '{"ok":true,"recording":true,"paused":false,"fps":%s,"backend":"%s","path":"%s"}\n' "$fps" "$backend" "$(json_esc "$out")"
        ;;
    delete)
        target="${2:-}"
        real_dir="$(realpath -m "$pic_dir" 2>/dev/null || printf '%s' "$pic_dir")"
        real_target="$(realpath -m "$target" 2>/dev/null || true)"
        case "$target" in
            *..*)
                echo '{"ok":false,"error":"invalid_path"}'
                exit 1
                ;;
        esac
        if [ -n "$real_target" ] && [ ! -L "$target" ] && [ "$(dirname "$real_target")" = "$real_dir" ] && [ "${real_target%.png}" != "$real_target" ]; then
            if [ -f "$real_target" ]; then
                rm -f "$real_target"
                echo '{"ok":true,"deleted":true}'
            else
                echo '{"ok":false,"error":"not_found"}'
            fi
        else
            echo '{"ok":false,"error":"invalid_path"}'
            exit 1
        fi
        ;;
    reveal)
        target="${2:-$pic_dir}"
        dir="$target"
        [ -f "$target" ] && dir="$(dirname "$target")"
        mkdir -p "$dir"
        setsid -f xdg-open "$dir" >/dev/null 2>&1
        echo '{"ok":true}'
        ;;
    *)
        echo "usage: dotz-shot.sh <region|screen|window|record-toggle [fps] [audio] [backend]|record-pause|record-status|delete <path>|reveal <path>>" >&2
        exit 2
        ;;
esac
