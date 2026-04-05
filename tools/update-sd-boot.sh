#!/bin/bash
# update-sd-boot.sh — update SD card boot partition with Foundation firmware + our kernel
# Run as root on st. SD must be inserted.
#
# Usage: bash update-sd-boot.sh /dev/mmcblk0

set -e

case "$1" in /dev/mmcblk[0-9]) ;; *) echo "Usage: $0 /dev/mmcblk0"; exit 1 ;; esac
[ "$(id -u)" = "0" ] || { echo "ERROR: Must run as root"; exit 1; }

P1="${1}p1"
MNT="/tmp/rpi5-boot"
PROJ="/chroot/claude/home/claude-agent/work/gentoo-arm64/gentoo-arm64"
BOOT_FILES="$PROJ/boot-files"

mkdir -p "$MNT"
mount "$P1" "$MNT"

echo "=== Before ==="
ls -lh "$MNT/"

# Firmware (Foundation originals — correct HDMI init)
cp "$BOOT_FILES/start4.elf" "$MNT/"
cp "$BOOT_FILES/fixup4.dat" "$MNT/"

# Config
cp "$BOOT_FILES/config.txt" "$MNT/"
cp "$BOOT_FILES/cmdline.txt" "$MNT/"

# DTBs (Foundation — correct register addresses, 78KB not 22KB)
cp "$BOOT_FILES/bcm2712-rpi-5-b.dtb" "$MNT/"
cp "$BOOT_FILES/bcm2712d0-rpi-5-b.dtb" "$MNT/" 2>/dev/null || true

# DT overlays (vc4-kms-v3d)
mkdir -p "$MNT/overlays"
cp "$BOOT_FILES/overlays/"*.dtbo "$MNT/overlays/"

# Kernel — our custom monolithic kernel
cp "$PROJ/Image-rpi5" "$MNT/"

echo ""
echo "=== After ==="
ls -lh "$MNT/"
ls -lh "$MNT/overlays/"
echo ""
cat "$MNT/config.txt"

sync
umount "$MNT"
echo ""
echo "=== Done! Try booting RPi5 ==="
