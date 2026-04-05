#!/bin/bash
# build-rpi5-on-shp.sh — cross-compile RPi5 kernel LOCALLY on shp
#
# Run on shp (10.15.0.16) — 14 physical cores, crossdev already installed
# Source stays clean — build output goes to build-rpi5/
#
# Usage: bash build-rpi5-on-shp.sh
#
# Prerequisites:
#   - crossdev -t aarch64-unknown-linux-musl (already on shp)
#   - kernel source dir next to this script

set -e

BASEDIR="$(cd "$(dirname "$0")" && pwd)"
DEVICE="rpi5"

# Find kernel source (try multiple names)
SRCDIR=""
for try in linux-6.18.18-gentoo linux-6.18.18 linux-6.19.10; do
    if [ -d "$BASEDIR/$try" ]; then
        SRCDIR="$BASEDIR/$try"
        break
    fi
done

if [ -z "$SRCDIR" ]; then
    echo "ERROR: No kernel source found!"
    echo "  wget https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.18.18.tar.xz"
    echo "  tar xf linux-6.18.18.tar.xz"
    exit 1
fi

echo "=== Source: $SRCDIR ==="

# Out-of-tree build — source stays clean, each device gets own build dir
BUILDDIR="$BASEDIR/build-${DEVICE}"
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

# Step 1: Copy base config
if [ -f "$BASEDIR/configs/${DEVICE}.config" ]; then
    cp "$BASEDIR/configs/${DEVICE}.config" "$BUILDDIR/.config"
    echo "=== Copied configs/${DEVICE}.config ==="
elif [ -f "$BASEDIR/.config-rpi5" ]; then
    cp "$BASEDIR/.config-rpi5" "$BUILDDIR/.config"
    echo "=== Copied .config-rpi5 ==="
else
    echo "=== No config found, using defconfig ==="
    $MAKE defconfig
fi

# Step 2: Adapt to kernel version
$MAKE olddefconfig
echo "=== olddefconfig done ==="

# Step 3: Monolithic — all =m → =y, no modules
echo "=== Converting to monolithic (=m → =y) ==="
sed -i 's/=m$/=y/' "$BUILDDIR/.config"

# RPi5 BCM2712 critical options
$SCFG --enable ARCH_BCM2835
$SCFG --enable PINCTRL_BCM2712
$SCFG --enable PINCTRL_BCM2835
$SCFG --enable BCM2835_MBOX
$SCFG --enable RASPBERRYPI_FIRMWARE
$SCFG --enable MMC_BCM2835
$SCFG --enable MMC_SDHCI_IPROC
$SCFG --enable USB_DWC3
$SCFG --enable USB_DWC2
$SCFG --enable USB_XHCI_HCD
$SCFG --enable USB_XHCI_PLATFORM
$SCFG --enable SERIAL_8250_BCM2835AUX
# BCM7271 (brcmuart) DISABLED — causes SError on RPi5 upstream kernel
$SCFG --disable SERIAL_8250_BCM7271
$SCFG --enable SERIAL_AMBA_PL011
$SCFG --enable BCM2835_WDT
$SCFG --enable DMA_BCM2835
$SCFG --enable CLK_BCM2835
$SCFG --enable CLK_RASPBERRYPI
$SCFG --enable BCM2835_POWER
$SCFG --enable RASPBERRYPI_POWER
$SCFG --enable GPIO_RASPBERRYPI_EXP
$SCFG --enable BCM_VIDEOCORE
$SCFG --enable RESET_RASPBERRYPI
$SCFG --enable BCMGENET
$SCFG --enable BCMASP

# PCIe — CRITICAL: RPi5 RP1 southbridge is behind PCIe!
$SCFG --enable PCIE_BRCMSTB
$SCFG --enable PCI

# WiFi + BT
$SCFG --enable BRCMFMAC
$SCFG --enable BRCMFMAC_SDIO
$SCFG --enable BT
$SCFG --enable BT_BCM
$SCFG --enable BT_HCIUART
$SCFG --enable BT_HCIUART_BCM

# Thermal / Power / CPUfreq
$SCFG --enable BCM2835_THERMAL
$SCFG --enable BCM2711_THERMAL
$SCFG --enable ARM_RASPBERRYPI_CPUFREQ
$SCFG --enable SENSORS_RASPBERRYPI_HWMON

# GPU + DRM
$SCFG --enable DRM_V3D
$SCFG --enable DRM_VC4

# Early framebuffer — FB_SIMPLE takes over firmware-initialized simplefb
# FB_SIMPLE conflicts with DRM_SIMPLEDRM, so disable SIMPLEDRM
$SCFG --enable FB
$SCFG --enable FB_CFB_FILLRECT
$SCFG --enable FB_CFB_COPYAREA
$SCFG --enable FB_CFB_IMAGEBLIT
$SCFG --enable FB_SIMPLE
$SCFG --disable DRM_SIMPLEDRM

# Filesystems
$SCFG --enable EXT4_FS
$SCFG --enable VFAT_FS
$SCFG --enable NLS_CODEPAGE_437
$SCFG --enable NLS_ISO8859_1

# initramfs support — embed initramfs.cpio.gz into kernel Image
$SCFG --enable BLK_DEV_INITRD
$SCFG --enable RD_GZIP
$SCFG --enable RD_XZ
$SCFG --enable RD_ZSTD
# TEMPORARILY DISABLED — debugging HDMI, no initramfs needed
# if [ -f "$BASEDIR/initramfs.cpio.gz" ]; then
#     $SCFG --set-str INITRAMFS_SOURCE "$BASEDIR/initramfs.cpio.gz"
#     echo "=== Embedding initramfs: $BASEDIR/initramfs.cpio.gz ==="
# else
#     echo "=== WARNING: initramfs.cpio.gz not found, kernel will have no initramfs ==="
# fi
$SCFG --set-str INITRAMFS_SOURCE ""
echo "=== initramfs DISABLED (debug mode) ==="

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

# No modules
$SCFG --disable MODULES

# Resolve dependencies
$MAKE olddefconfig
echo "=== Monolithic config applied ==="

# Step 4: Compile — local on shp, no distcc
JOBS=$(nproc)
echo "=== Local build on shp (-j${JOBS}) ==="

echo "=== Compiling Image + DTB (-j${JOBS}) ==="
time $MAKE -j${JOBS} Image broadcom/bcm2712-rpi-5-b.dtb 2>&1 | tee "$BASEDIR/build-${DEVICE}.log"

# Step 5: Collect output
cp "$BUILDDIR/arch/arm64/boot/Image" "$BASEDIR/Image-${DEVICE}"
cp "$BUILDDIR/arch/arm64/boot/dts/broadcom/bcm2712-rpi-5-b.dtb" "$BASEDIR/" 2>/dev/null || true

echo ""
echo "=== Build complete! ==="
ls -lh "$BASEDIR/Image-${DEVICE}"
ls -lh "$BASEDIR/bcm2712-rpi-5-b.dtb" 2>/dev/null
echo ""
echo "Source: $SRCDIR (untouched)"
echo "Build:  $BUILDDIR"
echo "Config: $BUILDDIR/.config (save to configs/${DEVICE}.config if happy)"
