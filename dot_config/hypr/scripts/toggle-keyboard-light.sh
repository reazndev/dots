#!/usr/bin/env bash
set -euo pipefail

for light in /sys/class/leds/*kbd_backlight*; do
    [[ -e "$light/brightness" ]] || continue
    device="${light##*/}"
    current=$(brightnessctl -d "$device" get)
    if (( current > 0 )); then
        brightnessctl -d "$device" set 0
    else
        brightnessctl -d "$device" set 100%
    fi
    exit 0
done

notify-send "Keyboard light" "Linux does not expose a keyboard-backlight device. Try the laptop's Fn key or firmware setting."
