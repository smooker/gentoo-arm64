#!/bin/bash
SHP="smooker@10.15.0.16"
DEST="~/gentoo-arm64"
PROJ="$(cd "$(dirname "$0")/.." && pwd)"

# Backup previous kernel + config
[ -f Image-rpi5 ] && cp Image-rpi5 Image-rpi5.prev
[ -f foundation-rpi5.config ] && cp foundation-rpi5.config foundation-rpi5.config.prev

scp -P1022 ${SHP}:${DEST}/Image-rpi5-foundation ./Image-rpi5
scp -P1022 ${SHP}:${DEST}/build-rpi5-foundation/.config ./foundation-rpi5.config

echo "=== Compressing to tftpboot ==="
gzip -c Image-rpi5 > "$PROJ/tftpboot/kernel_2712.img"
ls -lh Image-rpi5 "$PROJ/tftpboot/kernel_2712.img"

echo ""
echo "=== Deploy to rpi501 ==="
echo "  scp -P1022 $PROJ/tftpboot/kernel_2712.img rpi501:/boot/"
echo "  scp -P1022 foundation-rpi5.config rpi501:/boot/"
