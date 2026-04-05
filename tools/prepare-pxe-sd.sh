#!/bin/bash
# prepare-pxe-sd.sh — prepare SD card to enable RPi5 PXE network boot
#
# What it does:
#   1. Downloads RPi5 EEPROM firmware + recovery.bin (if not cached)
#   2. Creates boot.conf with BOOT_ORDER=0xf21 (network first, then SD)
#   3. Applies config to pieeprom → pieeprom.upd
#   4. Mounts SD boot partition, copies recovery.bin + pieeprom.upd
#
# After boot: RPi5 flashes EEPROM, LED blinks green, reboots into PXE.
#
# Run as root on st.
# Usage: bash prepare-pxe-sd.sh /dev/sdX1
#   /dev/sdX1 = SD card boot partition (FAT32, first partition)

set -e

SDPART="$1"
BASEDIR="$(cd "$(dirname "$0")" && pwd)"
CACHE="$BASEDIR/../tarballs"
MNTDIR="/mnt/sd-boot"
TFTP_IP="10.254.239.1"

# RPi5 EEPROM firmware URLs
EEPROM_BASE="https://raw.githubusercontent.com/raspberrypi/rpi-eeprom/master/firmware-2712/latest"
PIEEPROM="pieeprom-2026-02-23.bin"
RECOVERY="recovery.bin"

# --- Checks ---
[ "$(id -u)" = "0" ] || { echo "ERROR: Must run as root"; exit 1; }

if [ -z "$SDPART" ]; then
    echo "Usage: $0 /dev/sdX1"
    echo ""
    echo "Available block devices:"
    lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT | grep -E 'disk|part'
    exit 1
fi

[ -b "$SDPART" ] || { echo "ERROR: $SDPART is not a block device"; exit 1; }

command -v rpi-eeprom-config >/dev/null || {
    echo "ERROR: rpi-eeprom-config not found"
    echo "  emerge sys-boot/rpi-eeprom"
    exit 1
}

# --- Download firmware (cached in tarballs/) ---
mkdir -p "$CACHE"

for FILE in "$PIEEPROM" "$RECOVERY"; do
    if [ ! -f "$CACHE/$FILE" ]; then
        echo "Downloading $FILE ..."
        wget -q -O "$CACHE/$FILE" "$EEPROM_BASE/$FILE"
        echo "  saved: $CACHE/$FILE"
    else
        echo "Cached: $CACHE/$FILE"
    fi
done

# --- Create boot.conf ---
BOOTCONF=$(mktemp /tmp/boot.conf.XXXXXX)
cat > "$BOOTCONF" <<'CONF'
[all]
BOOT_UART=1
BOOT_ORDER=0xf21
CONF
echo "TFTP_IP=$TFTP_IP" >> "$BOOTCONF"

echo ""
echo "=== boot.conf ==="
cat "$BOOTCONF"
echo ""

# --- Build pieeprom.upd ---
UPDFILE=$(mktemp /tmp/pieeprom.upd.XXXXXX)
rpi-eeprom-config --config "$BOOTCONF" --out "$UPDFILE" "$CACHE/$PIEEPROM"
echo "pieeprom.upd created ($(stat -c%s "$UPDFILE") bytes)"

# --- Mount SD and deploy ---
mkdir -p "$MNTDIR"
mount "$SDPART" "$MNTDIR"
echo ""
echo "=== SD contents before ==="
ls -la "$MNTDIR/"

# Copy only EEPROM update files
cp "$UPDFILE" "$MNTDIR/pieeprom.upd"
cp "$CACHE/$RECOVERY" "$MNTDIR/recovery.bin"

echo ""
echo "=== SD contents after ==="
ls -la "$MNTDIR/"

sync
umount "$MNTDIR"
rm -f "$BOOTCONF" "$UPDFILE"

echo ""
echo "=== Done! ==="
echo "  BOOT_ORDER=0xf21 (network first, then SD)"
echo "  TFTP_IP=$TFTP_IP"
echo "  BOOT_UART=1 (serial debug enabled)"
echo ""
echo "Insert SD in RPi5 and power on."
echo "  → LED blinks green = EEPROM flashing"
echo "  → Reboots into PXE automatically"
echo "  → Run pxe-serve.sh on st to serve boot files"
