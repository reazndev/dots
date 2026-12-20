#!/usr/bin/env bash
set -euo pipefail

# Not wf-recorder: on a scaled monitor Hyprland 0.57 keeps one capture session for every
# frame it sends and slows down until logout. gpu-screen-recorder reads the screen
# through KMS, so the compositor is not involved.
recorder=gpu-screen-recorder

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
pid_file="$runtime_dir/hypr-region-recording.pid"
output_file="$runtime_dir/hypr-region-recording.path"

if [[ -f "$pid_file" ]]; then
    pid=$(<"$pid_file")
    if [[ "$pid" =~ ^[0-9]+$ && " $(pidof "$recorder") " == *" $pid "* ]]; then
        kill -INT "$pid"
        for _ in {1..50}; do
            kill -0 "$pid" 2>/dev/null || break
            sleep 0.1
        done
        rm -f "$pid_file"
        output=$(<"$output_file")
        rm -f "$output_file"
        # A file URI pastes as an attachment in chat apps and as a file in file managers
        printf 'file://%s\r\n' "$output" | wl-copy --type text/uri-list
        notify-send "Screen recording" "Recording saved and copied to clipboard."
        exit 0
    fi
    rm -f "$pid_file"
fi

if ! command -v slurp >/dev/null 2>&1 || ! command -v "$recorder" >/dev/null 2>&1; then
    notify-send "Screen recording" "Install slurp and $recorder to record a region."
    exit 1
fi

geometry=$(slurp -f '%wx%h+%x+%y') || exit 0
[[ -n "$geometry" ]] || exit 0

# The hardware encoder pads anything under 128 px with black bars, and a region that
# small is cheap to encode in software.
IFS='x+' read -r width height _ <<< "$geometry"
encoder=gpu
if (( width < 128 || height < 128 )); then encoder=cpu; fi

videos_dir="$HOME/Videos"
mkdir -p "$videos_dir"
output="$videos_dir/recording-$(date +'%Y-%m-%d_%H-%M-%S').mp4"

# -v no stops the once-a-second fps log.
"$recorder" -w "$geometry" -encoder "$encoder" -v no -o "$output" &
echo "$!" > "$pid_file"
echo "$output" > "$output_file"
notify-send "Screen recording" "Recording region. Press Super+Shift+R again to stop."
