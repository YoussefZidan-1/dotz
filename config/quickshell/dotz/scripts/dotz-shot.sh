#!/usr/bin/env sh
# Lossless PNG screenshot & gpu-screen-recorder wrapper for dotz.
# Modes: region | screen | window | record-toggle [fps] [audio:none|output|both] | delete <path> | reveal <path>
set -eu

mode="${1:-region}"
pic_dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
vid_dir="${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings"
pid_file="${XDG_RUNTIME_DIR:-/tmp}/dotz-recorder.pid"
stamp="$(date +%Y-%m-%d_%H-%M-%S)"

json_esc() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

case "$mode" in
    region)
        mkdir -p "$pic_dir"
        out="$pic_dir/shot-$stamp.png"
        geom="$(slurp 2>/dev/null || true)"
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
    record-toggle)
        if [ -f "$pid_file" ]; then
            rpid="$(cat "$pid_file" 2>/dev/null || true)"
            if [ -n "$rpid" ] && kill -0 "$rpid" 2>/dev/null; then
                kill -INT "$rpid" 2>/dev/null || true
                i=0
                while kill -0 "$rpid" 2>/dev/null && [ "$i" -lt 40 ]; do
                    sleep 0.1
                    i=$((i + 1))
                done
                rm -f "$pid_file"
                echo '{"ok":true,"recording":false}'
                exit 0
            fi
            rm -f "$pid_file"
        fi
        command -v gpu-screen-recorder >/dev/null 2>&1 || { echo '{"ok":false,"error":"gsr_missing"}'; exit 1; }
        fps="${2:-60}"
        audio="${3:-output}"
        case "$fps" in 30|60) ;; *) fps="60" ;; esac
        mkdir -p "$vid_dir"
        out="$vid_dir/rec-$stamp.mp4"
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
        rpid="$!"
        sleep 0.35
        if ! kill -0 "$rpid" 2>/dev/null; then
            echo '{"ok":false,"error":"gsr_failed"}'
            exit 1
        fi
        echo "$rpid" > "$pid_file"
        printf '{"ok":true,"recording":true,"fps":%s,"path":"%s"}\n' "$fps" "$(json_esc "$out")"
        ;;
    delete)
        target="${2:-}"
        case "$target" in
            "$pic_dir"/*.png)
                if [ -f "$target" ]; then
                    rm -f "$target"
                    echo '{"ok":true,"deleted":true}'
                else
                    echo '{"ok":false,"error":"not_found"}'
                fi
                ;;
            *)
                echo '{"ok":false,"error":"invalid_path"}'
                exit 1
                ;;
        esac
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
        echo "usage: dotz-shot.sh <region|screen|window|record-toggle [fps] [audio]|delete <path>|reveal <path>>" >&2
        exit 2
        ;;
esac
