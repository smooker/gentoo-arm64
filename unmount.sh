#!/bin/bash
# Unmount i disconnect vsichki loop devices za gentoo-arm64.img
BASEDIR="$(cd "$(dirname "$0")" && pwd)"
IMG="$BASEDIR/gentoo-arm64.img"

if [ "$(id -u)" != "0" ]; then
    echo "Triabva root! Polzvai: su -c \"$0\""
    exit 1
fi

# Proveri dali ima loop devices svyrzani s nashia image
LOOPS=$(losetup -j "$IMG" 2>/dev/null | cut -d: -f1)
if [ -z "$LOOPS" ]; then
    echo "Niama montirani loop devices za gentoo-arm64.img — veche e clean."
    exit 0
fi

# Unmount
umount "$BASEDIR/mnt/efi" 2>/dev/null && echo "Unmounted mnt/efi" || true
umount "$BASEDIR/mnt/root" 2>/dev/null && echo "Unmounted mnt/root" || true

# Disconnect loops
for l in $LOOPS; do
    if losetup -d "$l" 2>/dev/null; then
        echo "Disconnected $l"
    else
        echo "Ne moga da disconnect-na $l (mozhe veche e free)"
    fi
done

# Verifikacia
REMAINING=$(losetup -j "$IMG" 2>/dev/null | cut -d: -f1)
if [ -z "$REMAINING" ]; then
    echo "Clean."
else
    echo "VNIMANIE: ostanaha loop devices: $REMAINING"
fi
