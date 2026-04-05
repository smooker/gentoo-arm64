#!/bin/bash
# deploy-shp.sh — deploy build files to shp for cross-compilation
#
# Copies kernel build script, nbd build script, initramfs, configs, tarballs.
# Run from gentoo-arm64/ directory.
#
# Usage: bash deploy-shp.sh

set -e

SHP="10.15.0.16"
DEST="~/gentoo-arm64"
BASEDIR="$(cd "$(dirname "$0")" && pwd)"
TARBALLS="$BASEDIR/tarballs"

echo "=== Deploying to shp ($SHP) ==="

# 1. Build scripts
echo "--- Build scripts"
for f in build-nbd-aarch64.sh build-rpi5-on-shp.sh build-rpi5-foundation.sh build-rpi5-cross.sh; do
    if [ -f "$BASEDIR/$f" ]; then
        echo "    $f"
        scp "$BASEDIR/$f" ${SHP}:${DEST}/
    fi
done

# 2. Initramfs (for embedding in kernel)
if [ -f "$BASEDIR/initramfs.cpio.gz" ]; then
    echo "--- initramfs.cpio.gz"
    scp "$BASEDIR/initramfs.cpio.gz" ${SHP}:${DEST}/
else
    echo "--- WARNING: initramfs.cpio.gz not found, run mk-initramfs.sh first"
fi

# 3. Kernel config
if [ -f "$BASEDIR/configs/rpi5.config" ]; then
    ssh ${SHP} "mkdir -p ${DEST}/configs"
    echo "--- configs/rpi5.config"
    scp "$BASEDIR/configs/rpi5.config" ${SHP}:${DEST}/configs/
fi
if [ -f "$BASEDIR/.config-rpi5" ]; then
    echo "--- .config-rpi5"
    scp "$BASEDIR/.config-rpi5" ${SHP}:${DEST}/
fi

# 4. Foundation kernel source tarball
if [ -f "$BASEDIR/rpi-linux-6.12.y.tar.gz" ]; then
    echo "--- Foundation kernel source (rpi-linux-6.12.y.tar.gz)"
    rsync -P "$BASEDIR/rpi-linux-6.12.y.tar.gz" ${SHP}:${DEST}/
else
    echo "--- WARNING: rpi-linux-6.12.y.tar.gz not found"
fi

# 5. Source tarballs for nbd deps
echo "--- Source tarballs"
ssh ${SHP} "mkdir -p ${DEST}/src"
for f in zlib-1.3.2.tar.gz pcre2-10.44.tar.gz glib-2.84.4.tar.xz libffi-3.4.6.tar.gz nbd-3.27.0.tar.xz; do
    if [ -f "$TARBALLS/$f" ]; then
        echo "    $f"
        scp "$TARBALLS/$f" ${SHP}:${DEST}/src/
    fi
done

echo ""
echo "=== Done! ==="
echo ""
echo "On shp:"
echo "  cd ~/gentoo-arm64"
echo "  bash build-nbd-aarch64.sh     # nbd-client cross-compile"
echo "  bash build-rpi5-on-shp.sh     # upstream kernel + embedded initramfs"
echo "  bash build-rpi5-foundation.sh # Foundation kernel 6.12.y (RPi5 compatible)"
