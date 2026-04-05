#!/bin/bash
# prepare-sd.sh — partition, format and populate SD card for RPi5
#
# Run as root on st (NOT in chroot).
# WARNING: This DESTROYS all data on the target device!
#
# Usage: bash prepare-sd.sh /dev/mmcblk0
#
# SD card layout (64GB):
#   p1:  256MB  FAT32  boot (firmware, kernel, dtb, config)
#   p2:    8GB  ext4   root (Gentoo rootfs from qcow2)
#   p3:  rest   ext4   data

set -e

DEV="$1"
if [ -z "$DEV" ]; then
    echo "Usage: $0 /dev/mmcblk0"
    echo ""
    lsblk -d -o NAME,SIZE,MODEL | grep -v loop
    exit 1
fi

# Safety: ONLY mmcblk devices allowed
case "$DEV" in
    /dev/mmcblk[0-9]) ;;
    *) echo "ERROR: Only /dev/mmcblkN allowed! Got: $DEV"; exit 1 ;;
esac
[ -b "$DEV" ] || { echo "ERROR: $DEV not a block device"; exit 1; }
[ "$(id -u)" = "0" ] || { echo "ERROR: Must run as root"; exit 1; }

# Project dir — adjust if needed
PROJ="/chroot/claude/home/claude-agent/work/gentoo-arm64/gentoo-arm64"
BOOT_FILES="$PROJ/boot-files"
QCOW2="$PROJ/rpi5.qcow2"

echo "=== RPi5 SD card: $DEV ==="
echo "Source: $PROJ"
echo ""
echo "DESTROYS all data on $DEV!"
echo "Press Enter to continue, Ctrl+C to abort..."
read

# ============================================================
# 1. Partition
# ============================================================
echo "=== Partitioning ==="
umount ${DEV}* 2>/dev/null || true
umount ${DEV}p* 2>/dev/null || true

parted -s "$DEV" mklabel msdos
parted -s "$DEV" mkpart primary fat32 1MiB 257MiB
parted -s "$DEV" mkpart primary ext4 257MiB 8449MiB
parted -s "$DEV" mkpart primary ext4 8449MiB 100%
parted -s "$DEV" set 1 boot on

partprobe "$DEV"
sleep 2

# Detect partition naming
if [ -b "${DEV}p1" ]; then
    P1="${DEV}p1"; P2="${DEV}p2"; P3="${DEV}p3"
elif [ -b "${DEV}1" ]; then
    P1="${DEV}1"; P2="${DEV}2"; P3="${DEV}3"
else
    echo "ERROR: Cannot find partitions"; exit 1
fi
echo "  p1=$P1 (boot)  p2=$P2 (root)  p3=$P3 (data)"

# ============================================================
# 2. Format
# ============================================================
echo "=== Formatting ==="
mkfs.vfat -F 32 -n BOOT "$P1"
mkfs.ext4 -L ROOT -q "$P2"
mkfs.ext4 -L DATA -q "$P3"

# ============================================================
# 3. Mount
# ============================================================
echo "=== Mounting ==="
MNT_BOOT="/tmp/rpi5-boot"
MNT_ROOT="/tmp/rpi5-root"
MNT_DATA="/tmp/rpi5-data"
mkdir -p "$MNT_BOOT" "$MNT_ROOT" "$MNT_DATA"
mount "$P1" "$MNT_BOOT"
mount "$P2" "$MNT_ROOT"
mount "$P3" "$MNT_DATA"

# ============================================================
# 4. Boot partition
# ============================================================
echo "=== Boot partition ==="
cp "$BOOT_FILES/start4.elf" "$MNT_BOOT/"
cp "$BOOT_FILES/fixup4.dat" "$MNT_BOOT/"
cp "$BOOT_FILES/config.txt" "$MNT_BOOT/"
cp "$BOOT_FILES/cmdline.txt" "$MNT_BOOT/"
cp "$PROJ/Image-rpi5" "$MNT_BOOT/"
# DTBs — use Foundation DTBs (correct HDMI register addresses)
cp "$BOOT_FILES/bcm2712-rpi-5-b.dtb" "$MNT_BOOT/"
cp "$BOOT_FILES/bcm2712d0-rpi-5-b.dtb" "$MNT_BOOT/" 2>/dev/null || true
# DT overlays (vc4-kms-v3d required by config.txt)
if [ -d "$BOOT_FILES/overlays" ]; then
    mkdir -p "$MNT_BOOT/overlays"
    cp "$BOOT_FILES/overlays/"*.dtbo "$MNT_BOOT/overlays/"
fi
echo "  OK:"
ls -lh "$MNT_BOOT/"
ls -lh "$MNT_BOOT/overlays/" 2>/dev/null || true

# ============================================================
# 5. Root partition — from qcow2
# ============================================================
echo "=== Root partition (from qcow2) ==="

if [ -f "$QCOW2" ]; then
    modprobe nbd max_part=8 2>/dev/null || true
    qemu-nbd -c /dev/nbd0 "$QCOW2"
    sleep 2
    partprobe /dev/nbd0
    sleep 1

    # Show partitions
    echo "  qcow2 partitions:"
    fdisk -l /dev/nbd0 2>/dev/null | grep "^/dev/nbd0"

    # Mount root (p2, or p1 if single-partition)
    QR=""
    for try in /dev/nbd0p2 /dev/nbd0p1 /dev/nbd0; do
        if [ -b "$try" ]; then
            QR="$try"
            break
        fi
    done

    MNT_QCOW="/tmp/qcow2-root"
    mkdir -p "$MNT_QCOW"
    mount -o ro "$QR" "$MNT_QCOW"

    echo "  Copying rootfs (rsync)..."
    rsync -aHAX --info=progress2 "$MNT_QCOW/" "$MNT_ROOT/"

    umount "$MNT_QCOW"
    qemu-nbd -d /dev/nbd0
    echo "  rootfs OK"
else
    echo "  WARNING: $QCOW2 not found"
    echo "  Creating minimal busybox rootfs..."
    mkdir -p "$MNT_ROOT"/{bin,sbin,etc,proc,sys,dev,root,tmp,var,usr/{bin,sbin}}
    if [ -f "$PROJ/busybox-aarch64" ]; then
        cp "$PROJ/busybox-aarch64" "$MNT_ROOT/bin/busybox"
        chmod +x "$MNT_ROOT/bin/busybox"
        ln -sf busybox "$MNT_ROOT/bin/sh"
        ln -sf ../bin/busybox "$MNT_ROOT/sbin/init"
        echo "  Minimal busybox rootfs OK"
    fi
fi

# ============================================================
# 6. Fix configs for SD card boot
# ============================================================
echo "=== Fixing configs ==="

# fstab
cat > "$MNT_ROOT/etc/fstab" << 'FSTAB'
# /etc/fstab — RPi5 Gentoo ARM64
/dev/mmcblk0p1   /boot    vfat    defaults            0 2
/dev/mmcblk0p2   /        ext4    defaults,noatime    0 1
/dev/mmcblk0p3   /data    ext4    defaults,noatime    0 2
FSTAB

# hostname
echo "rpi501" > "$MNT_ROOT/etc/hostname"

# data mount point
mkdir -p "$MNT_ROOT/data"

echo "  fstab + hostname OK"

# ============================================================
# 7. Data partition
# ============================================================
echo "=== Data partition ==="
mkdir -p "$MNT_DATA/nbd" "$MNT_DATA/logs"
echo "  Created nbd/ logs/ dirs"

# ============================================================
# 8. Unmount
# ============================================================
echo "=== Syncing and unmounting ==="
sync
umount "$MNT_DATA"
umount "$MNT_ROOT"
umount "$MNT_BOOT"

echo ""
echo "=== SD card ready! ==="
echo ""
echo "Insert into RPi5, connect serial (ttyAMA10, 115200 baud)"
echo "initramfs: DHCP → no nbd: option → local boot from mmcblk0p2"
