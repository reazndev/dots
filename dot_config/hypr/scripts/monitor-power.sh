#!/usr/bin/env bash
set -euo pipefail

while IFS= read -r line; do
    if [[ "$line" == POWER_SUPPLY_NAME=ADP1 ]]; then
        hyprctl eval 'refresh_laptop_screen()'
    fi
done < <(stdbuf -oL udevadm monitor --kernel --subsystem-match=power_supply --property)
