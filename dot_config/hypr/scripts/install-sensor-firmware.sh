#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )); then
    echo "Run: sudo bash /home/reazn/.config/hypr/scripts/install-sensor-firmware.sh" >&2
    exit 1
fi

source_file=/home/reazn/.config/hypr/firmware/ishS_SI_5.8.0.7718.bin
expected=2d9f9bd732bfc80208b50645ff9fc6fdc1b046be71f7d4780ea6858d1676c759
actual=$(sha256sum "$source_file")
[[ "${actual%% *}" == "$expected" ]] || { echo "Firmware checksum mismatch" >&2; exit 1; }
[[ $(cat /sys/class/dmi/id/product_name) == 'HP OmniBook X Flip Laptop 14-fm0xxx' ]] || {
    echo "This installer is for the verified HP OmniBook X Flip 14-fm0xxx model." >&2
    exit 1
}

target=/usr/lib/firmware/intel/ish/ish_lnlm_12128606_604fc7b4_e4cc03e5_a24279ab.bin
if [[ -e "$target" ]]; then
    cp -a "$target" "$target.backup-$(date +%Y%m%d-%H%M%S)"
fi
install -Dm644 "$source_file" "$target"

# Explicit inclusion ensures early loading also sees the model-specific image.
install -d /etc/mkinitcpio.conf.d
printf 'FILES+=(%s)\n' "$target" > /etc/mkinitcpio.conf.d/50-omnibook-sensor.conf
mkinitcpio -P
echo "Sensor firmware installed. Reboot, then run: monitor-sensor --accel"
