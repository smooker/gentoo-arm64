#!/bin/bash
# Boot Gentoo ARM64 musl v QEMU (base image, raw)
# Ne iziskva root — kernel Image e izvyn image-a
BASEDIR="$(cd "$(dirname "$0")" && pwd)"

if [ ! -f "$BASEDIR/Image" ]; then
    echo "Niama kernel Image! Mount i kopirai:"
    echo "  su -c './mount.sh'"
    echo "  cp mnt/root/boot/Image ."
    echo "  su -c './unmount.sh'"
    exit 1
fi

if [ ! -f "$BASEDIR/gentoo-arm64.img" ]; then
    echo "Niama gentoo-arm64.img!"
    exit 1
fi

# Proveri dali image-yt ne e montiran
if losetup -j "$BASEDIR/gentoo-arm64.img" 2>/dev/null | grep -q loop; then
    echo "VNIMANIE: gentoo-arm64.img e montiran! Unmount pyrvo:"
    echo "  su -c './unmount.sh'"
    exit 1
fi

echo "=== Gentoo ARM64 musl QEMU (base) ==="
echo "CPU: cortex-a76, 4 cores, 8GB RAM, TCG multi-thread"
echo "SSH: localhost:1022"
echo "Exit: Ctrl-A X"
echo ""

qemu-system-aarch64 \
  -machine virt -cpu cortex-a76 -smp 4 -m 8G \
  -accel tcg,thread=multi \
  -kernel "$BASEDIR/Image" \
  -append "root=/dev/vda2 console=ttyAMA0" \
  -drive file="$BASEDIR/gentoo-arm64.img",format=raw,if=virtio,cache=unsafe \
  -netdev user,id=net0,hostfwd=tcp::1022-:1022 \
  -device virtio-net-device,netdev=net0 \
  -nographic
