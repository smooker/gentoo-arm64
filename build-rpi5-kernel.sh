#!/bin/bash
# build-rpi5-kernel.sh — compile gentoo-sources-6.18.18 for RPi5 in QEMU
#
# Run INSIDE QEMU as root:
#   bash /root/build-rpi5-kernel.sh
#
# Prerequisites:
#   - gentoo-sources-6.18.18 emerged (emerge sys-kernel/gentoo-sources)
#   - /root/.config-rpi5 copied from host (the 6.19.10 config with BCM2712)
#
# This script:
#   1. Copies .config to kernel source
#   2. Runs olddefconfig (adapts 6.19.10 config to 6.18.18)
#   3. Enables critical RPi5 options (safety check)
#   4. Compiles Image + dtbs + modules (-j4)
#   5. Installs modules

set -e

KVER="6.18.18-gentoo"
SRCDIR="/usr/src/linux-${KVER}"

if [ ! -d "$SRCDIR" ]; then
    echo "ERROR: $SRCDIR not found!"
    echo "Run: emerge sys-kernel/gentoo-sources"
    exit 1
fi

cd "$SRCDIR"

# Step 1: Copy base config
if [ -f /root/.config-rpi5 ]; then
    cp /root/.config-rpi5 .config
    echo "=== Copied .config-rpi5 (from 6.19.10) ==="
elif [ -f .config ]; then
    echo "=== Using existing .config ==="
else
    echo "ERROR: No .config found! Copy .config-rpi5 to /root/"
    exit 1
fi

# Step 2: Adapt to this kernel version (limit to 2 cores — QEMU is slow)
nice -n 19 make -j2 olddefconfig
echo "=== olddefconfig done ==="

# Step 3: MONOLITHIC kernel — convert ALL =m to =y (no modules!)
echo "=== Converting to monolithic kernel (all =m → =y) ==="
sed -i 's/=m$/=y/' .config

# Ensure critical RPi5 options are present
scripts/config --enable ARCH_BCM2835
scripts/config --enable PINCTRL_BCM2712
scripts/config --enable PINCTRL_BCM2835
scripts/config --enable BCM2835_MBOX
scripts/config --enable RASPBERRYPI_FIRMWARE
scripts/config --enable MMC_BCM2835
scripts/config --enable MMC_SDHCI_IPROC
scripts/config --enable USB_DWC3
scripts/config --enable USB_DWC2
scripts/config --enable USB_XHCI_HCD
scripts/config --enable USB_XHCI_PLATFORM
scripts/config --enable SERIAL_8250_BCM2835AUX
scripts/config --enable SERIAL_8250_BCM7271
scripts/config --enable SERIAL_AMBA_PL011
scripts/config --enable BCM2835_WDT
scripts/config --enable DMA_BCM2835
scripts/config --enable CLK_BCM2835
scripts/config --enable CLK_RASPBERRYPI
scripts/config --enable BCM2835_POWER
scripts/config --enable RASPBERRYPI_POWER
scripts/config --enable GPIO_RASPBERRYPI_EXP
scripts/config --enable BCM_VIDEOCORE
scripts/config --enable RESET_RASPBERRYPI
scripts/config --enable BCMGENET
scripts/config --enable BCMASP

# PCIe — CRITICAL: RPi5 RP1 southbridge is behind PCIe!
scripts/config --enable PCIE_BRCMSTB
scripts/config --enable PCI

# WiFi + BT
scripts/config --enable BRCMFMAC
scripts/config --enable BRCMFMAC_SDIO
scripts/config --enable BT
scripts/config --enable BT_BCM
scripts/config --enable BT_HCIUART
scripts/config --enable BT_HCIUART_BCM

# Thermal / Power / CPUfreq
scripts/config --enable BCM2835_THERMAL
scripts/config --enable BCM2711_THERMAL
scripts/config --enable ARM_RASPBERRYPI_CPUFREQ
scripts/config --enable SENSORS_RASPBERRYPI_HWMON

# GPU
scripts/config --enable DRM_V3D
scripts/config --enable DRM_VC4

# Filesystems
scripts/config --enable EXT4_FS
scripts/config --enable EFI_PARTITION
scripts/config --enable MSDOS_PARTITION
scripts/config --enable VFAT_FS
scripts/config --enable NLS_CODEPAGE_437
scripts/config --enable NLS_ISO8859_1

# initramfs support (content added later)
scripts/config --enable BLK_DEV_INITRD
scripts/config --enable RD_GZIP
scripts/config --enable RD_XZ
scripts/config --enable RD_ZSTD

# Crypto (dm-crypt / LUKS)
scripts/config --enable DM_CRYPT
scripts/config --enable CRYPTO
scripts/config --enable CRYPTO_AES
scripts/config --enable CRYPTO_XTS
scripts/config --enable CRYPTO_SHA256
scripts/config --enable CRYPTO_SHA512
scripts/config --enable CRYPTO_ESSIV
scripts/config --enable CRYPTO_USER_API_HASH
scripts/config --enable CRYPTO_USER_API_SKCIPHER

# NBD root support (needs initramfs with nbd-client + mount)
scripts/config --enable BLK_DEV_NBD
scripts/config --enable NET
scripts/config --enable INET
scripts/config --enable IP_PNP
scripts/config --enable IP_PNP_DHCP

# Disable modules support entirely
scripts/config --disable MODULES

# Re-run olddefconfig to resolve dependencies
nice -n 19 make -j2 olddefconfig
echo "=== Monolithic config applied (no modules) ==="

# Step 4: Compile — ALL on shp via distcc (QEMU too slow for local compile)
export PATH="/usr/lib/distcc/bin:$PATH"
JOBS=14   # shp: 14 physical cores

if ! command -v distcc >/dev/null 2>&1; then
    echo "ERROR: distcc not found! emerge distcc first"
    exit 1
fi
HOSTS=$(distcc-config --get-hosts 2>/dev/null || echo "")
if [ -z "$HOSTS" ]; then
    echo "ERROR: distcc hosts not configured!"
    echo "Run: distcc-config --set-hosts '10.15.0.16'"
    exit 1
fi
echo "=== distcc → $HOSTS (-j${JOBS}) ==="
echo "=== QEMU only orchestrates, shp compiles ==="
echo "=== MONOLITHIC kernel — no modules, single Image ==="
time make -j${JOBS} Image broadcom/bcm2712-rpi-5-b.dtb 2>&1 | tee /root/kernel-build.log

echo ""
echo "=== Build complete! ==="
echo "Kernel: $(ls -lh arch/arm64/boot/Image)"
echo "DTB:    $(ls arch/arm64/boot/dts/broadcom/bcm2712*.dtb 2>/dev/null || echo 'NOT FOUND — check dts path')"

# Copy kernel + DTB to /boot (no modules — monolithic!)
cp arch/arm64/boot/Image /boot/Image-${KVER}
mkdir -p /boot/dtbs
cp arch/arm64/boot/dts/broadcom/bcm2712*.dtb /boot/dtbs/ 2>/dev/null || true
echo "=== Kernel + DTBs copied to /boot ==="
echo "=== Monolithic — no /lib/modules needed ==="
echo ""
echo "Done! To use on RPi5:"
echo "  /boot/Image-${KVER}"
echo "  /boot/dtbs/bcm2712-rpi-5-b.dtb"
