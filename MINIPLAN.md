# Miniplan — Gentoo ARM64 musl template setup

## Sled emerge-webrsync

1. emerge vim, openssh
2. sshd config: Port 1022, PermitRootLogin yes (za sega)
3. rc-update add sshd default
4. qemu.sh: hostfwd=tcp::1022-:1022
5. PS1 s ISO timestamp + cherveno "qemu" v /root/.bashrc
6. iptables/ip6tables: DROP all INPUT, ACCEPT samo:
   - port 1022 (ssh)
   - ESTABLISHED,RELATED
   - loopback
   - DHCP client (udp 67→68)
   - ICMPv6 (NDP, RA, NS/NA)
   - DHCPv6 client (udp 547→546)
7. make.conf: CFLAGS, MAKEOPTS, distcc
8. Test: ssh -p 1022 root@localhost ot hosta

## First boot strategy za Motorola
- hostapd WiFi AP pri boot (bez ekran!)
- sshd na 1022 — edinstven nachin za dostup
- USB tethering kato fallback
- Bez tova triabva UART serial (trudno na telefon)

## Konvertirane v qcow2 + device cloning

Kato template-yt e stabilen:
```bash
# 1. Konvertirane raw → qcow2
qemu-img convert -f raw -O qcow2 gentoo-arm64.img gentoo-arm64.qcow2

# 2. Snapshot na base sytoianie
qemu-img snapshot -c base gentoo-arm64.qcow2

# 3. Device clone s backing file (samo razlikite!)
qemu-img create -f qcow2 -b gentoo-arm64.qcow2 -F qcow2 rpi501.qcow2
qemu-img create -f qcow2 -b gentoo-arm64.qcow2 -F qcow2 sm1-evert.qcow2
qemu-img create -f qcow2 -b gentoo-arm64.qcow2 -F qcow2 sm2-vicky.qcow2

# 4. Za SD karta: convert obratno v raw
qemu-img convert -f qcow2 -O raw rpi501.qcow2 rpi501.img
dd if=rpi501.img of=/dev/sdX bs=4M status=progress
```

## RPi 5 SD card image — checklist

### В QEMU (сега):
- [x] `emerge --sync` — gentoo-sources-6.18.18 налично (2026-04-05)
- [ ] `ACCEPT_KEYWORDS="~arm64"` в make.conf
- [ ] `emerge gentoo-sources` (6.18.18, RPi5 BCM2712 поддръжка от 6.7+)
- [ ] Kernel config: BCM2712, MMC_BCM2835, GENET, V3D, VC4, USB_DWC2/DWC3
- [ ] `make -j4 Image dtbs modules` (в QEMU, или cross-compile от ST)
- [ ] `emerge raspberrypi-firmware` (start4.elf, fixup4.dat, bootcode.bin)
- [x] Базови пакети: openssh, vim, dhcpcd (без chrony засега)

### Boot partition (FAT32, /dev/mmcblk0p1):
- [ ] config.txt: `arm_64bit=1, kernel=Image, dtb=bcm2712-rpi-5-b.dtb`
- [ ] cmdline.txt: `root=/dev/mmcblk0p2 rootfstype=ext4 rootwait console=ttyAMA10,115200`
- [ ] start4.elf, fixup4.dat, bcm2712-rpi-5-b.dtb, overlays/

### Root partition (ext4, /dev/mmcblk0p2):
- [ ] /boot/Image (kernel)
- [ ] /lib/modules/6.6.x/ (modules)
- [ ] fstab: mmcblk0p1 → /boot, mmcblk0p2 → /
- [ ] hostname: rpi501
- [ ] sshd на порт 1022, PermitRootLogin yes
- [ ] eth0 DHCP
- [ ] OpenVPN → lemyr (после)

### Изнасяне:
- [ ] `qemu-img convert -f qcow2 -O raw rpi5.qcow2 rpi501.img`
- [ ] ИЛИ: mount qcow2, rsync към нов raw image с правилните partitions
- [ ] `dd if=rpi501.img of=/dev/sdX bs=4M status=progress`

## Sledvashti stypki

- [x] Kernel kompilacia (6.19.10 cross-compiled, 2026-03-28)
- [x] fstab, hostname, serial konzola, DHCP
- [x] QEMU boot — RABOTI! (2026-03-28)
- [x] emerge --sync (gentoo-sources-6.18.18 nalichno, 2026-04-05)
- [x] bazovi paketi: vim, openssh, dhcpcd (bez chrony)
- [ ] make.conf: CFLAGS, distcc, MAKEOPTS
- [ ] RPi 5 kernel config (BCM2712) — gentoo-sources-6.18.18
- [ ] dd na SD karta za RPi 5

## Posle

- Motorola kernel port
- distcc klient → shp/st
- OpenVPN → lemyr
