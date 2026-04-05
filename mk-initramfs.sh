#!/bin/bash
# mk-initramfs.sh — pack initramfs cpio archive
#
# Run from gentoo-arm64/ directory.
# Output: initramfs.cpio.gz (for kernel boot)
#
# Usage: bash mk-initramfs.sh

set -e

BASEDIR="$(cd "$(dirname "$0")" && pwd)"
RAMFS="$BASEDIR/initramfs"
OUT="$BASEDIR/initramfs.cpio.gz"

echo "=== Building initramfs ==="

# Check binaries exist
for bin in busybox-aarch64 nbd-client-aarch64; do
    if [ ! -f "$BASEDIR/$bin" ]; then
        echo "ERROR: $bin not found in $BASEDIR"
        exit 1
    fi
done

# Ensure directory structure
mkdir -p "$RAMFS"/{bin,dev,proc,sys,mnt/root,etc,sbin,usr/bin,usr/sbin}

# Copy binaries
cp "$BASEDIR/busybox-aarch64" "$RAMFS/bin/busybox"
cp "$BASEDIR/nbd-client-aarch64" "$RAMFS/bin/nbd-client"
chmod +x "$RAMFS/bin/busybox" "$RAMFS/bin/nbd-client" "$RAMFS/init"

# Create busybox symlinks
echo "--- Creating busybox symlinks..."
cd "$RAMFS/bin"
for applet in sh ash mount umount ip ifconfig udhcpc cat echo mkdir \
              mknod sleep ln ls grep cut tr tail head seq basename \
              blockdev switch_root; do
    [ -L "$applet" ] || ln -sf busybox "$applet"
done

# sbin symlinks
cd "$RAMFS/sbin"
for applet in switch_root; do
    [ -L "$applet" ] || ln -sf ../bin/busybox "$applet"
done

echo "--- Contents:"
find "$RAMFS" -type f -o -type l | sort | while read f; do
    echo "  $f"
done

# Pack
echo "--- Packing cpio..."
cd "$RAMFS"
find . -print0 | cpio --null -o --format=newc 2>/dev/null | gzip -9 > "$OUT"

echo ""
echo "=== Done: $(ls -lh "$OUT") ==="
echo "=== Kernel cmdline example: ==="
echo '  root=/dev/nbd0 nbd_server=10.15.0.1 nbd_port=10809 nbd_export=rpi5 ip=dhcp'
