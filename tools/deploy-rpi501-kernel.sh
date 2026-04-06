#!/bin/bash
# deploy-rpi501-kernel.sh — deploy kernel to rpi501 via SSH and reboot
# Run from st as smooker
# Usage: bash deploy-rpi501-kernel.sh [--no-reboot]

set -eo pipefail

PROJ="/chroot/claude/home/claude-agent/work/gentoo-arm64/gentoo-arm64"
RPI="rpi501"
PORT="1022"
KERNEL="$PROJ/tftpboot/kernel_2712.img"
CONFIG="$PROJ/kernels/foundation-rpi5.config"

[ -f "$KERNEL" ] || { echo "ERROR: $KERNEL not found"; exit 1; }

echo "=== Deploying to $RPI ==="
scp -P${PORT} "$KERNEL" ${RPI}:/tmp/
[ -f "$CONFIG" ] && scp -P${PORT} "$CONFIG" ${RPI}:/tmp/

echo "=== Backup + install ==="
ssh -p${PORT} ${RPI} "
    cp /boot/kernel_2712.img /boot/kernel_2712.img.prev 2>/dev/null
    cp /tmp/kernel_2712.img /boot/
    [ -f /tmp/foundation-rpi5.config ] && cp /tmp/foundation-rpi5.config /boot/
    sync
    ls -lh /boot/kernel_2712.img*
"

if [ "$1" = "--no-reboot" ]; then
    echo "=== Done (no reboot) ==="
else
    echo "=== Rebooting $RPI ==="
    ssh -p${PORT} ${RPI} reboot || true
fi
