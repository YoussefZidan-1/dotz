#!/usr/bin/env sh
# Lossless PNG screenshot & gpu-screen-recorder wrapper for dotz.
# Modes: region | screen | window | record-toggle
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
        mkdir -p "$vid_dir"
        out="$vid_dir/rec-$stamp.mp4"
        gpu-screen-recorder -w screen -f 60 -a default_output -o "$out" >/dev/null 2>&1 &
        rpid="$!"
        sleep 0.35
        if ! kill -0 "$rpid" 2>/dev/null; then
            echo '{"ok":false,"error":"gsr_failed"}'
            exit 1
        fi
        echo "$rpid" > "$pid_file"
        printf '{"ok":true,"recording":true,"path":"%s"}\n' "$(json_esc "$out")"
        ;;
    *)
        echo "usage: dotz-shot.sh <region|screen|window|record-toggle>" >&2
        exit 2
        ;;
esac
