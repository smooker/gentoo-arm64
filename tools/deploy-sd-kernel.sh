#!/bin/bash
# deploy-sd-kernel.sh — deploy kernel to SD boot partition on st
# Run as root on st (SD card inserted)
# Usage: bash deploy-sd-kernel.sh

set -eo pipefail

PROJ="/chroot/claude/home/claude-agent/work/gentoo-arm64/gentoo-arm64"
BOOT="/tmp/rpi5-boot"
DEV="/dev/mmcblk0p1"
KERNEL="$PROJ/tftpboot/kernel_2712.img"
CONFIG="$PROJ/kernels/foundation-rpi5.config"

[ "$(id -u)" = "0" ] || { echo "ERROR: Must run as root"; exit 1; }
[ -f "$KERNEL" ] || { echo "ERROR: $KERNEL not found"; exit 1; }
[ -b "$DEV" ] || { echo "ERROR: $DEV not found — SD inserted?"; exit 1; }

# Mount if needed
if ! mountpoint -q "$BOOT" 2>/dev/null; then
    mkdir -p "$BOOT"
    mount "$DEV" "$BOOT"
    echo "Mounted $DEV on $BOOT"
fi

# Backup current kernel
if [ -f "$BOOT/kernel_2712.img" ]; then
    cp "$BOOT/kernel_2712.img" "$BOOT/kernel_2712.img.prev"
    echo "Backup: kernel_2712.img → kernel_2712.img.prev"
fi

# Deploy new kernel
cp "$KERNEL" "$BOOT/kernel_2712.img"
echo "Deployed: kernel_2712.img ($(stat -c%s "$BOOT/kernel_2712.img") bytes)"

# Deploy config if available
if [ -f "$CONFIG" ]; then
    cp "$CONFIG" "$BOOT/foundation-rpi5.config"
    echo "Deployed: foundation-rpi5.config"
fi

ls -lh "$BOOT"/kernel_2712.img*
sync
umount "$BOOT"
echo "Done. SD unmounted."
