#!/bin/bash
# deploy-nbd-build.sh — copy nbd cross-compile files to shp
#
# Run from st (inside chroot or host).
# Copies build script + source tarballs + nbd source to shp.
#
# Usage: bash deploy-nbd-build.sh

set -e

SHP="10.15.0.16"
DEST="~/gentoo-arm64/src"
BASEDIR="$(cd "$(dirname "$0")" && pwd)"
TARBALLS="$BASEDIR/tarballs"

echo "=== Deploying nbd cross-compile files to shp ($SHP) ==="

# 1. Build script
echo "--- build-nbd-aarch64.sh"
scp "$BASEDIR/build-nbd-aarch64.sh" ${SHP}:~/gentoo-arm64/

# 2. Create src dir on shp
ssh ${SHP} "mkdir -p ${DEST}"

# 3. All source tarballs from tarballs/ (except kernel)
echo "--- Source tarballs"
for f in zlib-1.3.2.tar.gz pcre2-10.44.tar.gz glib-2.84.4.tar.xz libffi-3.4.6.tar.gz nbd-3.27.0.tar.xz; do
    if [ -f "$TARBALLS/$f" ]; then
        echo "    $f"
        scp "$TARBALLS/$f" ${SHP}:${DEST}/
    else
        echo "    MISSING: $f"
    fi
done

echo ""
echo "=== Done! ==="
echo "Next steps:"
echo "  1. ssh ${SHP}"
echo "  2. cd ~/gentoo-arm64"
echo "  3. bash build-nbd-aarch64.sh"
echo ""
echo "After build:"
echo "  scp ${SHP}:~/gentoo-arm64/nbd-client-aarch64 $BASEDIR/"
