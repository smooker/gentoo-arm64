#!/bin/bash
# build-rpi5-foundation.sh — cross-compile RPi Foundation kernel for RPi5
#
# Uses raspberrypi/linux rpi-6.12.y (Foundation kernel with BCM2712 patches)
# Compatible with Foundation DTB (78KB) + Foundation firmware (start4.elf)
#
# Run on shp (10.15.0.16) — 14 physical cores, crossdev already installed
# Source stays clean — build output goes to build-rpi5-foundation/
#
# Usage: bash build-rpi5-foundation.sh

set -eo pipefail

BASEDIR="$(cd "$(dirname "$0")" && pwd)"
DEVICE="rpi5"

# Foundation kernel source
SRCDIR="$BASEDIR/linux-rpi-6.12.y"
if [ ! -d "$SRCDIR" ]; then
    echo "ERROR: $SRCDIR not found!"
    echo "  Download: curl -L -o rpi-linux-6.12.y.tar.gz https://github.com/raspberrypi/linux/archive/refs/heads/rpi-6.12.y.tar.gz"
    echo "  Extract:  tar xf rpi-linux-6.12.y.tar.gz"
    exit 1
fi

echo "=== Source: $SRCDIR ==="
echo "=== Kernel: $(head -4 $SRCDIR/Makefile | tail -3 | tr '\n' ' ') ==="

# Out-of-tree build
BUILDDIR="$BASEDIR/build-${DEVICE}-foundation"
mkdir -p "$BUILDDIR"

# Crossdev toolchain
CROSS=aarch64-unknown-linux-musl-
if ! command -v ${CROSS}gcc >/dev/null 2>&1; then
    echo "ERROR: ${CROSS}gcc not found!"
    echo "Install: crossdev -t aarch64-unknown-linux-musl"
    exit 1
fi
echo "=== Toolchain: $(${CROSS}gcc --version | head -1) ==="

MAKE="make -C $SRCDIR O=$BUILDDIR ARCH=arm64 CROSS_COMPILE=${CROSS}"
SCFG="$SRCDIR/scripts/config --file $BUILDDIR/.config"

# Step 1: Start with RPi5 defconfig (Foundation kernel has bcm2712_defconfig)
if [ -f "$SRCDIR/arch/arm64/configs/bcm2712_defconfig" ]; then
    $MAKE bcm2712_defconfig
    echo "=== Used bcm2712_defconfig (Foundation RPi5 defconfig) ==="
else
    echo "=== No bcm2712_defconfig, using defconfig ==="
    $MAKE defconfig
fi

# Step 2: Convert to monolithic (=m -> =y, no modules)
echo "=== Converting to monolithic (=m -> =y) ==="
sed -i 's/=m$/=y/' "$BUILDDIR/.config"

# Disable modules
$SCFG --disable MODULES

# Early framebuffer — FB_SIMPLE (firmware simplefb, confirmed working)
$SCFG --enable FB
$SCFG --enable FB_CFB_FILLRECT
$SCFG --enable FB_CFB_COPYAREA
$SCFG --enable FB_CFB_IMAGEBLIT
$SCFG --enable FB_SIMPLE
$SCFG --disable DRM_SIMPLEDRM

# Framebuffer console
$SCFG --enable FRAMEBUFFER_CONSOLE

# Filesystems (for root)
$SCFG --enable EXT4_FS
$SCFG --enable VFAT_FS
$SCFG --enable NLS_CODEPAGE_437
$SCFG --enable NLS_ISO8859_1

# initramfs support
$SCFG --enable BLK_DEV_INITRD
$SCFG --enable RD_GZIP
$SCFG --enable RD_XZ
$SCFG --enable RD_ZSTD
# No embedded initramfs for now (debug mode)
$SCFG --set-str INITRAMFS_SOURCE ""
echo "=== initramfs DISABLED (debug mode) ==="

# WiFi + BT firmware (brcmfmac needs firmware at probe time, before rootfs)
$SCFG --set-str EXTRA_FIRMWARE "brcm/brcmfmac43455-sdio.bin brcm/brcmfmac43455-sdio.raspberrypi,5-model-b.bin brcm/brcmfmac43455-sdio.raspberrypi,5-model-b.txt brcm/brcmfmac43455-sdio.clm_blob brcm/BCM4345C0.hcd brcm/BCM4345C0.raspberrypi,5-model-b.hcd regulatory.db regulatory.db.p7s"
$SCFG --set-str EXTRA_FIRMWARE_DIR "$BASEDIR/firmware"
echo "=== WiFi/BT firmware embedded ==="

# Verify firmware files exist before build
EXTRA_FW=$(grep '^CONFIG_EXTRA_FIRMWARE=' "$BUILDDIR/.config" | sed 's/CONFIG_EXTRA_FIRMWARE="//;s/"$//')
FW_DIR=$(grep '^CONFIG_EXTRA_FIRMWARE_DIR=' "$BUILDDIR/.config" | sed 's/CONFIG_EXTRA_FIRMWARE_DIR="//;s/"$//')
for fw in $EXTRA_FW; do
    if [ ! -f "$FW_DIR/$fw" ]; then
        echo "ERROR: Missing firmware: $FW_DIR/$fw"
        exit 1
    fi
    echo "  firmware OK: $fw"
done

# Crypto (dm-crypt / LUKS)
$SCFG --enable DM_CRYPT
$SCFG --enable CRYPTO_AES
$SCFG --enable CRYPTO_XTS
$SCFG --enable CRYPTO_SHA256
$SCFG --enable CRYPTO_SHA512

# NBD root
$SCFG --enable BLK_DEV_NBD
$SCFG --enable IP_PNP
$SCFG --enable IP_PNP_DHCP

# Debug: netconsole
$SCFG --enable NETCONSOLE

# Resolve dependencies after monolithic conversion
$MAKE olddefconfig
echo "=== Monolithic config applied ==="

# Step 3: Compile
JOBS=$(nproc)
echo "=== Local build on shp (-j${JOBS}) ==="

echo "=== Compiling Image + DTBs (-j${JOBS}) ==="
time $MAKE -j${JOBS} Image dtbs 2>&1 | awk '{print strftime("[%Y-%m-%d %H:%M:%S]"), $0; fflush()}' | tee "$BASEDIR/build-${DEVICE}-foundation.log"

# Step 4: Collect output
cp "$BUILDDIR/arch/arm64/boot/Image" "$BASEDIR/Image-${DEVICE}-foundation"

# Copy Foundation DTBs
for dtb in bcm2712-rpi-5-b.dtb bcm2712d0-rpi-5-b.dtb; do
    src="$BUILDDIR/arch/arm64/boot/dts/broadcom/$dtb"
    if [ -f "$src" ]; then
        cp "$src" "$BASEDIR/$dtb.foundation-built"
        echo "=== DTB: $dtb ==="
    fi
done

echo ""
echo "=== Build complete! ==="
ls -lh "$BASEDIR/Image-${DEVICE}-foundation"
ls -lh "$BASEDIR/"*.foundation-built 2>/dev/null
echo ""
echo "Source: $SRCDIR (untouched)"
echo "Build:  $BUILDDIR"
echo "Config: $BUILDDIR/.config"
echo ""
echo "=== Next: copy to tftpboot/ ==="
echo "  cp Image-${DEVICE}-foundation tftpboot/Image-rpi5"
echo "  cp Image-${DEVICE}-foundation tftpboot/kernel_2712.img"
