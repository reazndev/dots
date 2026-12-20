#!/usr/bin/env bash
# Collects files from several Dolphin folders and pastes them all into one.
#   add    copies Dolphin's selection and adds it to the stash
#   paste  puts the whole stash on the clipboard, pastes it into Dolphin, and empties the stash
#   clear  empties the stash
# The stash holds paths, not copies, so stashing a large file costs no disk space.
set -eu

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/file-stash"
paths_file="$state_dir/paths"
summary_file="$state_dir/summary.json"
mkdir -p "$state_dir"
touch "$paths_file"

notify() { notify-send -a "File stash" -i edit-copy "$@"; }

send_ctrl() {
    hyprctl dispatch "hl.dsp.send_shortcut({ mods = \"CTRL\", key = \"$1\" })" >/dev/null
}

# Ctrl+C and Ctrl+V mean something else in other windows, such as a terminal.
require_dolphin() {
    [[ $(hyprctl activewindow -j | jq -r .class) == org.kde.dolphin ]] && return
    notify "Focus a Dolphin window first"
    exit 1
}

# Drops paths that were deleted or moved since they were stashed.
prune_missing() {
    local path kept=()
    while IFS= read -r path; do
        [[ -e $path ]] && kept+=("$path")
    done <"$paths_file"
    printf '%s\n' "${kept[@]}" | grep . >"$paths_file" || true
}

# The bar watches this file, so it never has to measure files itself.
write_summary() {
    local path
    while IFS= read -r path; do
        printf '%s\t%s\t%s\n' "$(du -sb "$path" | cut -f1)" "$([[ -d $path ]] && echo true || echo false)" "$path"
    done <"$paths_file" |
        jq -Rn '[inputs | split("\t") | {bytes: (.[0] | tonumber), dir: (.[1] == "true"), path: .[2]}]
            | {count: length, bytes: (map(.bytes) | add // 0), items: .}' \
            >"$summary_file.tmp"
    mv "$summary_file.tmp" "$summary_file"
}

add() {
    require_dolphin
    # Cleared first, so the loop below only sees what this Ctrl+C copied
    wl-copy --clear
    send_ctrl C

    local uris=""
    for _ in {1..20}; do
        uris=$(wl-paste --no-newline --type text/uri-list 2>/dev/null || true)
        [[ -n $uris ]] && break
        sleep 0.05
    done
    if [[ -z $uris ]]; then
        notify "Select files in Dolphin first"
        exit 1
    fi

    local uri path
    while IFS= read -r uri; do
        uri=${uri%$'\r'}
        [[ $uri == file://* ]] || continue
        path=${uri#file://}
        printf '%b\n' "${path//%/\\x}" >>"$paths_file"
    done <<<"$uris"

    # Stashing the same file twice keeps one entry
    awk '!seen[$0]++' "$paths_file" >"$paths_file.tmp" && mv "$paths_file.tmp" "$paths_file"
    prune_missing
    write_summary
}

paste() {
    require_dolphin
    prune_missing
    if ! grep -q . "$paths_file"; then
        write_summary
        notify "The stash is empty"
        exit 1
    fi

    jq -rR '"file://" + (split("/") | map(@uri) | join("/")) + "\r"' "$paths_file" \
        | wl-copy --type text/uri-list
    send_ctrl V

    # The clipboard keeps the list, so Ctrl+V still works if Dolphin missed the paste
    : >"$paths_file"
    write_summary
}

clear_stash() {
    : >"$paths_file"
    write_summary
}

case "${1:-}" in
add) add ;;
paste) paste ;;
clear) clear_stash ;;
*)
    echo "usage: $0 add|paste|clear" >&2
    exit 2
    ;;
esac
