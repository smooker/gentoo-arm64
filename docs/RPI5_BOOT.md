# RPi5 Boot Reference

## Boot process

1. **EEPROM bootloader** (built into BCM2712) — first stage, always runs
2. Reads boot partition (FAT32, first partition on SD)
3. Loads `start4.elf` + `fixup4.dat` — GPU firmware (VideoCore)
4. Reads `config.txt` → loads kernel + DTB
5. Default kernel name: `kernel_2712.img` (NOT kernel8.img like RPi4)
6. If SD boot fails → automatic PXE/TFTP fallback (no config needed)

## RPi4 vs RPi5

| | RPi4 (BCM2711) | RPi5 (BCM2712) |
|---|---|---|
| First stage | start4.elf from SD | EEPROM bootloader (built-in) |
| Default kernel | `kernel8.img` | `kernel_2712.img` |
| Network boot | Must be enabled | PXE/TFTP fallback by default |
| Display | VideoCore VI direct | RP1 southbridge via PCIe |
| UART | ttyAMA0 / ttyS0 | ttyAMA10 (via RP1) |
| PCIe | None (1 lane on CM4) | Required — RP1 behind PCIe |
| USB | Direct on SoC | Via RP1 (PCIe) |
| Ethernet | bcmgenet direct | bcmgenet via RP1 |

## RP1 southbridge — critical

RPi5 has the RP1 chip connected via PCIe. Almost all I/O goes through it:
USB, Ethernet, HDMI, GPIO, UART. If `PCIE_BRCMSTB` doesn't init early,
nothing works (no display, no network, no USB).

Kernel must have `PCIE_BRCMSTB=y` (not module).

## Boot partition layout (FAT32)

```
/boot (mmcblk0p1)
├── start4.elf          GPU firmware
├── fixup4.dat          GPU firmware fixup
├── config.txt          Boot config
├── cmdline.txt         Kernel cmdline
├── kernel_2712.img     Kernel Image (or custom name via kernel= in config.txt)
└── bcm2712-rpi-5-b.dtb Device tree
```

## config.txt essentials

```
arm_64bit=1
# kernel=kernel_2712.img  (default, can omit)
device_tree=bcm2712-rpi-5-b.dtb
enable_uart=1
gpu_mem=64
```

## cmdline.txt

```
console=tty1 console=ttyAMA10,115200 root=/dev/mmcblk0p2 rootfstype=ext4 rootwait
```

- `tty1` = HDMI framebuffer console
- `ttyAMA10` = RPi5 serial (via RP1, NOT ttyAMA0)
- Both consoles active — kernel output on both

## HDMI display requirements

RPi5 HDMI goes through: CPU → PCIe → RP1 → HDMI controller → DRM/VC4.
For early video (before DRM_VC4 init), kernel needs:

- `CONFIG_DRM_SIMPLEDRM=y` — generic framebuffer from firmware
- `CONFIG_SYSFB_SIMPLEFB=y` — system framebuffer support
- `CONFIG_FRAMEBUFFER_CONSOLE=y` — fbcon on top

Without SIMPLEDRM, screen stays black until full DRM_VC4 initializes
(which requires PCIe + RP1 to be up first).

## PXE/TFTP network boot

RPi5 EEPROM falls back to PXE automatically when SD boot fails.
TFTP root needs the same files as the boot partition.
DHCP server provides IP + TFTP server address (option 66).

Useful for development — iterate without touching SD card.

### Bind-mount workflow (st)

Claude подготвя файловете в `tftpboot/` вътре в проекта.
Smooker bind-mount-ва директорията към `/tftpboot` на host-a:

```bash
# На st като root:
mount --bind /chroot/claude/home/claude-agent/work/gentoo-arm64/gentoo-arm64/tftpboot /tftpboot
```

Предимства:
- Claude може да update-ва файлове директно (Image, DTB, config.txt)
- Промените са видими за TFTP сървъра веднага (без копиране)
- Няма нужда от root достъп за Claude — пише в chroot, smooker bind-mount-ва веднъж
- RPi5 boot-ва по мрежа от `/tftpboot` без промяна на SD карта

Пътища:
- Chroot (Claude): `~/work/gentoo-arm64/gentoo-arm64/tftpboot/`
- Host (smooker): `/chroot/claude/home/claude-agent/work/gentoo-arm64/gentoo-arm64/tftpboot/`
- TFTP root: `/tftpboot/` (bind-mount от горното)

### tftpboot/ съдържание

```
/tftpboot/
├── Image-rpi5              Наше ядро (monolithic, ~77MB)
├── start4.elf              Foundation firmware (от оригинален SD)
├── fixup4.dat              Foundation firmware fixup
├── bcm2712-rpi-5-b.dtb     Foundation DTB (78KB, НЕ upstream 22KB!)
├── bcm2712d0-rpi-5-b.dtb   Foundation DTB за D0 stepping
├── config.txt              Boot config (dtoverlay=vc4-kms-v3d)
├── cmdline.txt             Kernel cmdline
└── overlays/
    ├── vc4-kms-v3d.dtbo    DRM overlay (generic)
    ├── vc4-kms-v3d-pi5.dtbo  DRM overlay (RPi5 specific)
    └── vc4-kms-v3d-pi4.dtbo  DRM overlay (RPi4 fallback)
```

## Critical kernel options (monolithic, all =y)

```
# SoC
ARCH_BCM2835=y
PINCTRL_BCM2712=y
BCM2835_MBOX=y
RASPBERRYPI_FIRMWARE=y

# PCIe — CRITICAL: RP1 behind PCIe
PCIE_BRCMSTB=y
PCI=y

# SD card
MMC_BCM2835=y
MMC_SDHCI_IPROC=y

# USB (via RP1)
USB_DWC3=y
USB_DWC2=y
USB_XHCI_HCD=y

# Ethernet (via RP1)
BCMGENET=y

# Serial (via RP1)
SERIAL_AMBA_PL011=y  # ttyAMA10

# Display — early framebuffer
FB=y
FB_SIMPLE=y           # firmware simplefb — CONFIRMED WORKING
FB_CFB_FILLRECT=y
FB_CFB_COPYAREA=y
FB_CFB_IMAGEBLIT=y
# DRM_SIMPLEDRM=n    # conflicts with FB_SIMPLE, don't enable both
DRM_V3D=y
DRM_VC4=y

# Debug
NETCONSOLE=y
FRAMEBUFFER_CONSOLE=y

# Boot
BLK_DEV_INITRD=y
```

## Lessons learned

1. Don't use `kernel=Image-rpi5` in config.txt — use default `kernel_2712.img` name
2. RPi5 auto-falls back to TFTP if SD fails — useful for debug
3. **FB_SIMPLE=y е правилният early framebuffer** (НЕ DRM_SIMPLEDRM). Stock RPi OS ползва
   FB_SIMPLE. Firmware-ът създава simplefb DT node, FB_SIMPLE го поема. ПОТВЪРДЕНО 2026-04-05.
4. Everything on RPi5 depends on PCIe/RP1 — if PCIe fails, device is blind
5. UART is ttyAMA10, NOT ttyAMA0 (RPi4 habit)
6. **КРИТИЧНО: Upstream DTB ≠ Foundation DTB!** Upstream kernel 6.19.10 DTB е 22KB,
   Foundation е 78KB. HDMI register адреси са РАЗЛИЧНИ (upstream: `0x7c701400`,
   Foundation: `0x7ef00700`). Firmware-ът (start4.elf) чете DTB-то за HDMI init —
   грешни адреси = ивици на екрана. ВИНАГИ ползвай Foundation DTB + firmware.
7. `config.txt` ТРЯБВА да има `dtoverlay=vc4-kms-v3d` — без него firmware-ът
   не зарежда DRM overlay и HDMI не работи правилно.
8. Bind-mount workflow: Claude пише в `tftpboot/`, smooker bind-mount-ва към
   `/tftpboot` — бърза итерация без SD card.
9. **SError Interrupt / kernel panic** след успешен framebuffer init (2026-04-05) —
   вероятно от driver probe на хардуер с грешни адреси (Foundation DTB + upstream kernel
   несъвместимост), или PCIe/RP1 init проблем. TODO: debug с earlycon/netconsole.
