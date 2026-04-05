#!/bin/bash
# Mount gentoo-arm64.img s idmapped mount
# TRIABVA ROOT: su -c "./mount.sh"
BASEDIR="$(cd "$(dirname "$0")" && pwd)"
cd "$BASEDIR"

if [ "$(id -u)" != "0" ]; then
    echo "Triabva root! Polzvai: su -c \"$0\""
    exit 1
fi

# Pochisti stari loop devices za tozi image
for l in $(losetup -j gentoo-arm64.img 2>/dev/null | cut -d: -f1); do
    umount ${l}p1 ${l}p2 2>/dev/null
    losetup -d "$l" 2>/dev/null
done

losetup -fP gentoo-arm64.img
LOOP=$(losetup -j gentoo-arm64.img | cut -d: -f1 | head -1)
echo "Loop device: $LOOP"
chown smooker:smooker ${LOOP} ${LOOP}p1 ${LOOP}p2
mount -t ext4 -o X-mount.idmap=b:0:1000:65536 ${LOOP}p2 mnt/root && echo "Mounted mnt/root (idmapped)" || echo "GRESHKA: mount mnt/root"
mount -t vfat ${LOOP}p1 mnt/efi && echo "Mounted mnt/efi" || echo "GRESHKA: mount mnt/efi"
