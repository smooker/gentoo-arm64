#!/bin/bash
# fix-sd-boot.sh — fix SD card kernel name for RPi5
# Run as root on st.

set -e

case "$1" in /dev/mmcblk[0-9]) ;; *) echo "Usage: $0 /dev/mmcblk0"; exit 1 ;; esac
[ "$(id -u)" = "0" ] || { echo "ERROR: Must run as root"; exit 1; }

P1="${1}p1"
MNT="/tmp/rpi5-boot"

mkdir -p "$MNT"
mount "$P1" "$MNT"

# Copy kernel as default RPi5 name
cp "$MNT/Image-rpi5" "$MNT/kernel_2712.img"

# Comment out kernel= so firmware uses default name
sed -i 's/^kernel=.*/# kernel=Image-rpi5/' "$MNT/config.txt"

echo "=== Boot partition: ==="
ls -lh "$MNT/"
echo ""
cat "$MNT/config.txt"

sync
umount "$MNT"
echo ""
echo "=== Done. Boot RPi5! ==="
