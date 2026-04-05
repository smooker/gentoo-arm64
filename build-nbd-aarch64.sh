#!/bin/bash
# build-nbd-aarch64.sh — cross-compile nbd-client (static) for aarch64-musl
#
# Run on shp (10.15.0.16) where crossdev aarch64-unknown-linux-musl-gcc is installed.
# Based on working x86 static build from tmp/src_ro/nbd/nbd/go.sh
#
# Usage: bash build-nbd-aarch64.sh
#
# Prerequisites on shp:
#   - crossdev -t aarch64-unknown-linux-musl (already installed)
#   - meson + ninja (for glib)
#   - Source tarballs in $BASEDIR/src/ (deploy-nbd-build.sh puts them there)
#
# Principle: NO pkg-config. All paths are explicit CFLAGS/LDFLAGS relative to SYSROOT.

set -e

BASEDIR="$(cd "$(dirname "$0")" && pwd)"
SRCDIR="$BASEDIR/src"
SYSROOT="$BASEDIR/src/aarch64-sysroot"
CROSS=aarch64-unknown-linux-musl-
CC="${CROSS}gcc"
AR="${CROSS}ar"
RANLIB="${CROSS}ranlib"
STRIP="${CROSS}strip"
JOBS=$(nproc)

# Verify crossdev toolchain
if ! command -v ${CC} >/dev/null 2>&1; then
    echo "ERROR: ${CC} not found! Install: crossdev -t aarch64-unknown-linux-musl"
    exit 1
fi
echo "=== Toolchain: $(${CC} --version | head -1) ==="
echo "=== Jobs: ${JOBS} ==="
echo "=== Sysroot: ${SYSROOT} ==="

mkdir -p "$SYSROOT"/{lib,include}
mkdir -p "$SRCDIR"

# ============================================================
# Step 1: zlib-1.3.2
# ============================================================
echo ""
echo "========================================="
echo "=== Step 1/5: zlib-1.3.2 ==="
echo "========================================="

cd "$SRCDIR"
if [ ! -d zlib-1.3.2 ]; then
    tar xf zlib-1.3.2.tar.gz
fi
cd zlib-1.3.2
make -f Makefile.in distclean 2>/dev/null || true

CC="$CC" AR="$AR" RANLIB="$RANLIB" \
    ./configure --static --prefix="$SYSROOT"
make -j${JOBS}
make install
echo "=== zlib OK: $(ls -lh $SYSROOT/lib/libz.a) ==="

# ============================================================
# Step 2: libffi (required by glib)
# ============================================================
echo ""
echo "========================================="
echo "=== Step 2/5: libffi-3.4.6 ==="
echo "========================================="

cd "$SRCDIR"
if [ ! -d libffi-3.4.6 ]; then
    tar xf libffi-3.4.6.tar.gz
fi
cd libffi-3.4.6
make distclean 2>/dev/null || true

./configure --host=aarch64-unknown-linux-musl \
    --prefix="$SYSROOT" \
    --enable-static --disable-shared
make -j${JOBS}
make install
echo "=== libffi OK: $(ls -lh $SYSROOT/lib/libffi.a 2>/dev/null || ls -lh $SYSROOT/lib64/libffi.a 2>/dev/null) ==="

# Fix: libffi sometimes installs to lib64
if [ -f "$SYSROOT/lib64/libffi.a" ] && [ ! -f "$SYSROOT/lib/libffi.a" ]; then
    cp "$SYSROOT/lib64/libffi.a" "$SYSROOT/lib/"
    mkdir -p "$SYSROOT/include"
    cp "$SYSROOT/lib64/../include/ffi.h" "$SYSROOT/include/" 2>/dev/null || true
    cp "$SYSROOT/lib64/../include/ffitarget.h" "$SYSROOT/include/" 2>/dev/null || true
fi

# ============================================================
# Step 3: pcre2-10.44
# ============================================================
echo ""
echo "========================================="
echo "=== Step 3/5: pcre2-10.44 ==="
echo "========================================="

cd "$SRCDIR"
if [ ! -d pcre2-10.44 ]; then
    tar xf pcre2-10.44.tar.gz
fi
cd pcre2-10.44
make distclean 2>/dev/null || true

./configure --host=aarch64-unknown-linux-musl \
    --prefix="$SYSROOT" \
    --enable-static --disable-shared
make -j${JOBS}
make install
echo "=== pcre2 OK: $(ls -lh $SYSROOT/lib/libpcre2-8.a) ==="

# ============================================================
# Step 4: glib-2.84.4 (meson)
# ============================================================
echo ""
echo "========================================="
echo "=== Step 4/5: glib-2.84.4 ==="
echo "========================================="

cd "$SRCDIR"
if [ ! -d glib-2.84.4 ]; then
    tar xf glib-2.84.4.tar.xz
fi

# Create meson cross-file — NO pkg-config, direct paths only
cat > "$SRCDIR/aarch64-musl-cross.txt" << CROSSEOF
[binaries]
c = '$(command -v ${CC})'
ar = '$(command -v ${AR})'
strip = '$(command -v ${STRIP})'

[built-in options]
c_args = ['-I${SYSROOT}/include']
c_link_args = ['-L${SYSROOT}/lib']

[properties]
needs_exe_wrapper = true

[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
CROSSEOF

echo "=== Cross-file created ==="

cd glib-2.84.4
rm -rf build-aarch64

meson setup build-aarch64 \
    --cross-file "$SRCDIR/aarch64-musl-cross.txt" \
    --prefix="$SYSROOT" \
    --default-library=static \
    -Dtests=false \
    -Dglib_debug=disabled \
    -Dintrospection=disabled \
    -Dnls=disabled \
    -Dgtk_doc=false \
    -Dman-pages=disabled \
    -Ddocumentation=false \
    -Dselinux=disabled \
    -Dlibmount=disabled \
    -Dxattr=false

ninja -C build-aarch64 -j${JOBS}
ninja -C build-aarch64 install

echo "=== glib OK: $(ls -lh $SYSROOT/lib/libglib-2.0.a) ==="

# ============================================================
# Step 5: nbd-3.27.0 (nbd-client only)
# ============================================================
echo ""
echo "========================================="
echo "=== Step 5/5: nbd-3.27.0 (nbd-client) ==="
echo "========================================="

cd "$SRCDIR"
# Always re-extract to ensure clean source (patch applies cleanly only once)
rm -rf nbd-3.27.0
tar xf nbd-3.27.0.tar.xz
cd nbd-3.27.0
make distclean 2>/dev/null || true
rm -f config.cache config.status

# PATCH nbd-client.c: nbd-3.27.0 bug — persist_mode_main() definition is
# inside #if HAVE_NETLINK (line 939-1205), but the CALL SITE at line 1713
# has NO #if HAVE_NETLINK guard. With --without-libnl (HAVE_NETLINK=0),
# the function definition is skipped but the call still compiles →
# "implicit declaration of function persist_mode_main" error.
# Fix: wrap lines 1713-1727 with #if HAVE_NETLINK / #endif.
if ! grep -q 'PATCHED: persist_mode' nbd-client.c; then
    patch -p1 <<'PATCHEOF'
--- a/nbd-client.c
+++ b/nbd-client.c
@@ -1710,6 +1710,7 @@
 		}
 	}

+#if HAVE_NETLINK /* PATCHED: persist_mode_main needs netlink */
 	if (netlink) {
 		int index = -1;
 		if (cur_client->dev) {
@@ -1726,6 +1727,7 @@
 		return 0;
 	}
 	/* Go daemon */
+#endif /* HAVE_NETLINK */

 #ifndef NOFORK
 	if(!nofork) {
PATCHEOF
    echo "=== Patched nbd-client.c: persist_mode_main guard added ==="
else
    echo "=== nbd-client.c already patched ==="
fi
grep -n 'PATCHED\|persist_mode' nbd-client.c | head -5

# Determine glib lib directory (lib or lib64)
GLIB_LIBDIR="$SYSROOT/lib"
GLIB_INTERNAL="$SYSROOT/lib/glib-2.0/include"
if [ ! -f "$GLIB_LIBDIR/libglib-2.0.a" ] && [ -f "$SYSROOT/lib64/libglib-2.0.a" ]; then
    GLIB_LIBDIR="$SYSROOT/lib64"
    GLIB_INTERNAL="$SYSROOT/lib64/glib-2.0/include"
fi

./configure \
    --host=aarch64-unknown-linux-musl \
    --without-gnutls \
    --without-libnl \
    GLIB_CFLAGS="-I${SYSROOT}/include/glib-2.0 -I${GLIB_INTERNAL} -DPCRE2_STATIC" \
    GLIB_LIBS="-L${GLIB_LIBDIR} -lglib-2.0 -L${SYSROOT}/lib -lpcre2-8 -lffi -lz -latomic -lm -pthread"

make nbd-client \
    LDFLAGS="-all-static -L${GLIB_LIBDIR} -L${SYSROOT}/lib"

echo ""
echo "========================================="
echo "=== RESULT ==="
echo "========================================="
file nbd-client
ls -lh nbd-client
$STRIP nbd-client
echo "=== After strip: ==="
file nbd-client
ls -lh nbd-client

# Copy to output
cp nbd-client "$BASEDIR/nbd-client-aarch64"
echo ""
echo "=== Output: $BASEDIR/nbd-client-aarch64 ==="
echo "=== ALL DONE! ==="
