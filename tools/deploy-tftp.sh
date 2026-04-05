#!/bin/bash
# deploy-tftp.sh — copy RPi5 boot files to /tftpboot
#
# Run as root on st.
# Usage: bash deploy-tftp.sh

set -e

TFTP="/tftpboot"
PROJ="/chroot/claude/home/claude-agent/work/gentoo-arm64/gentoo-arm64"
BOOT="$PROJ/boot-files"

mkdir -p "$TFTP"

echo "=== Deploying RPi5 to $TFTP ==="

# Firmware
cp "$BOOT/start4.elf" "$TFTP"
cp "$BOOT/fixup4.dat" "$TFTP"
echo "  firmware OK"

# Config (strip kernel= line, RPi5 uses kernel_2712.img by default)
sed '/^kernel=/d' "$BOOT/config.txt" > "$TFTP/config.txt"
cp "$BOOT/cmdline.txt" "$TFTP"
echo "  config OK"

# Kernel + DTB
cp "$PROJ/kernels/Image-rpi5" "$TFTP/kernel_2712.img"
cp "$PROJ/bcm2712-rpi-5-b.dtb.upstream" "$TFTP/bcm2712-rpi-5-b.dtb"
echo "  kernel + dtb OK"

echo ""
ls -lh "$TFTP"/{start4.elf,fixup4.dat,config.txt,cmdline.txt,kernel_2712.img,bcm2712-rpi-5-b.dtb}
echo ""
echo "=== Done. Restart RPi5 to PXE boot ==="
