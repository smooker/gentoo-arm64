#!/bin/bash
# Boot Gentoo ARM64 musl — rpi5 overlay (qcow2)
BASEDIR="$(cd "$(dirname "$0")" && pwd)"

if [ ! -f "$BASEDIR/Image" ]; then
    echo "Niama kernel Image! Mount i kopirai:"
    echo "  su -c './mount.sh'"
    echo "  cp mnt/root/boot/Image ."
    echo "  su -c './unmount.sh'"
    exit 1
fi

if [ ! -f "$BASEDIR/rpi5.qcow2" ]; then
    echo "Niama rpi5.qcow2!"
    exit 1
fi

echo "=== Gentoo ARM64 musl QEMU — rpi5 overlay ==="
echo "CPU: cortex-a76, 4 cores, 8GB RAM, TCG multi-thread"
echo "Disk: rpi5.qcow2 (backed by gentoo-arm64-base.qcow2)"
echo "SSH: localhost:10122"
echo "Exit: Ctrl-A X"
echo ""

qemu-system-aarch64 \
  -machine virt -cpu cortex-a76 -smp 4 -m 8G \
  -accel tcg,thread=multi \
  -kernel "$BASEDIR/Image" \
  -append "root=/dev/vda2 console=ttyAMA0" \
  -drive file="$BASEDIR/rpi5.qcow2",format=qcow2,if=virtio,cache=unsafe \
  -netdev user,id=net0,hostfwd=tcp::10122-:22 \
  -device virtio-net-device,netdev=net0 \
  -nographic
