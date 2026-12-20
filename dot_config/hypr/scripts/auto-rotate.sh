#!/usr/bin/env bash
set -euo pipefail

command -v monitor-sensor >/dev/null || exit 0
# Prevent duplicate listeners when testing manually or restarting the session.
exec 9>"${XDG_RUNTIME_DIR:?}/hypr-auto-rotate.lock"
flock -n 9 || exit 0

last_orientation=""
while IFS= read -r line; do
    if [[ "$line" =~ orientation([[:space:]]changed)?:[[:space:]](normal|left-up|bottom-up|right-up) ]]; then
        orientation="${BASH_REMATCH[2]}"
        [[ "$orientation" != "$last_orientation" ]] || continue
        case "$orientation" in
            normal) transform=0 ;;
            left-up) transform=1 ;;
            bottom-up) transform=2 ;;
            right-up) transform=3 ;;
        esac
        if hyprctl eval "refresh_laptop_screen($transform)"; then
            last_orientation="$orientation"
        fi
    fi
done < <(LC_ALL=C stdbuf -oL monitor-sensor --accel)
