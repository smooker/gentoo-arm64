# Gentoo ARM64 musl — QEMU disk image build guide

Rabotna direktoria: `work/gentoo-arm64/gentoo-arm64/` (v claude chroot na build host)
Build host: vsqka x86_64 Gentoo mashina s crossdev (st, sw2, drug)
Data: 2026-03-28, updated 2026-04-05

## 1. Stage3 download

```bash
wget -c "https://distfiles.gentoo.org/releases/arm64/autobuilds/20260327T140102Z/stage3-arm64-musl-openrc-20260327T140102Z.tar.xz"
```
Razmer: 211MB, SHA512 verificiran.

## 2. Disk image

```bash
# 8GB raw image (raw za lesen dd kym SD karta posle)
truncate -s 8G gentoo-arm64.img

# GPT partition table: 256MB EFI + ostaналото root
parted gentoo-arm64.img mklabel gpt
parted gentoo-arm64.img mkpart EFI fat32 1MiB 257MiB
parted gentoo-arm64.img mkpart root ext4 257MiB 100%
parted gentoo-arm64.img set 1 boot on
```

Output:
```
WARNING: You are not superuser.  Watch out for permissions.
(warning-ite ne prechat — parted raboti vyrhu fail)
```

## 3. Loop device setup

```bash
# Kato root:
su -c "losetup -fP $(pwd)/gentoo-arm64.img && losetup -l | grep gentoo"

# Output:
# /dev/loop0  0  0  0  0  /mnt/hdd/.../gentoo-arm64.img  0  512

# Dai ownership na smooker:
su -c "chown smooker:smooker /dev/loop0 /dev/loop0p1 /dev/loop0p2"
```

## 4. Format partitions

```bash
mkfs.fat -F32 /dev/loop0p1
mkfs.ext4 /dev/loop0p2
```

Output:
```
mkfs.fat 4.2 (2021-01-31)
mke2fs 1.47.0 (5-Feb-2023)
Creating filesystem with 2031104 4k blocks and 507904 inodes
Filesystem UUID: 730602b7-d88f-4acf-a837-b5c00511a616
```

## 5. Mount i extract stage3

```bash
mkdir -p mnt/root mnt/efi
mount /dev/loop0p2 mnt/root
mount /dev/loop0p1 mnt/efi
tar xpf stage3-arm64-musl-openrc-20260327T140102Z.tar.xz \
    --xattrs-include='*.*' --numeric-owner -C mnt/root
```

### 5.1 idmapped mount (util-linux 2.39+)

Vmesto da polzvash `su -c` za vsichko, mozhe da mount-nesh s UID remap:

```bash
# Vmesto obiknovenoto mount:
mount -o X-mount.idmap=b:0:1000:65536 /dev/loop0p2 mnt/root
```

Tova map-va:
- root(0) vyrhu host-a → smooker(1000) — mozhe da pishesh kato user
- Faylovete vytre zapazsvat realnite si UID-ove (root=0)
- Format: `b:source_start:dest_start:count`
  - `b` = both uid+gid
  - `0:1000:65536` = UID 0-65535 se vizhdат kato 1000-66535

Iziskvania:
- Linux kernel >= 5.12
- util-linux >= 2.39 (`mount --version` za proverka)
- sw2: util-linux 2.41.3 — poddryzha go

Testirano i raboti na sw2 (2026-03-28):
```
ls -la mnt/root/  →  vsichko pokazva smooker:smooker
```
Mozhe da se pishe bez su -c!

## 6. UEFI firmware (AAVMF)

```bash
# Proverka:
ls /usr/share/AAVMF/AAVMF_CODE.fd
# Ako niama: emerge sys-firmware/edk2-aarch64

# EFI variables file:
dd if=/dev/zero of=nvram.fd bs=1M count=4
```

## 6.1 Mount iziskva root

```bash
# mount e syscall koito iziskva CAP_SYS_ADMIN — samo root mozhe
# zatova vsichko v edin su:
su -c "mount /dev/loop0p2 $(pwd)/mnt/root && mount /dev/loop0p1 $(pwd)/mnt/efi && tar xpf $(pwd)/stage3-arm64-musl-openrc-20260327T140102Z.tar.xz --xattrs-include='*.*' --numeric-owner -C $(pwd)/mnt/root"
```

## 7. Kernel (cross-compile ot host, NE v QEMU!)

### 7.1 Crossdev toolchain

Na build host-a i na shp (za distcc):
```bash
crossdev -t aarch64-unknown-linux-musl
```

VAZHNO: GCC versiite na build host i shp TRIABVA da sa ednakvi za distcc!
```bash
# Proveri i na dvete mashini:
aarch64-unknown-linux-musl-gcc --version | head -1
```

### 7.2 Kernel source

Edin source — mnogo devices. Source ostava chist (`O=` out-of-tree build).

```bash
# Download (veche go imame kato linux-6.19.10/):
wget -c "https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.18.18.tar.xz"
tar xf linux-6.18.18.tar.xz
```

Struktura:
```
gentoo-arm64/
├── linux-6.19.10/          # kernel source (shared, NE se pipva!)
├── configs/
│   └── rpi5.config         # RPi5 .config (save sled uspeshen build)
├── build-rpi5/             # out-of-tree build output (avtomatichno)
├── build-motorola/         # (posle)
├── build-mks-pi/           # (posle)
├── Image-rpi5              # gotov kernel
├── bcm2712-rpi-5-b.dtb     # gotov DTB
└── build-rpi5-cross.sh     # build skript
```

### 7.3 Kompilacia (cross-compile ot host)

```bash
bash build-rpi5-cross.sh
# 1. Kopira .config-rpi5 (ili configs/rpi5.config) v build-rpi5/
# 2. olddefconfig + monolitno (=m → =y, MODULES=n)
# 3. Cross-compile s distcc (-j nproc+14)
# 4. Output: Image-rpi5 + bcm2712-rpi-5-b.dtb
# 5. Source ostava chist!
```

Sled uspeshen build, zapazi config-a:
```bash
cp build-rpi5/.config configs/rpi5.config
```

### 7.4 Instalirane v QEMU image-a

```bash
su -c './mount.sh'
cp Image-rpi5 mnt/root/boot/Image
mkdir -p mnt/root/boot/dtbs
cp bcm2712-rpi-5-b.dtb mnt/root/boot/dtbs/
su -c './unmount.sh'
```

## 8. QEMU boot

```bash
qemu-system-aarch64 \
  -machine type=virt,gic-version=3 \
  -cpu cortex-a76 \
  -accel tcg,thread=multi \
  -smp 4 \
  -m 8G \
  -drive file=/usr/share/AAVMF/AAVMF_CODE.fd,format=raw,if=pflash,readonly=on \
  -drive file=nvram.fd,format=raw,if=pflash \
  -drive file=gentoo-arm64.img,format=raw,if=none,id=disk0 \
  -device virtio-blk-device,drive=disk0 \
  -device virtio-net-pci,netdev=net0 \
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \
  -serial mon:stdio \
  -nographic
```

## 9. Cleanup

```bash
umount mnt/efi mnt/root
losetup -d /dev/loop0
```

---

## Template arhitektura

Tozi image e BASE TEMPLATE za vsichki ARM64 mashini.
Obshtoto (stage3, portage, packages, make.conf) e edno.
Razlichno e samo kernel config + firmware.

```
gentoo-arm64-musl (base template — tozi image)
├── QEMU virt (defconfig) — testove
├── RPi 5 (cortex-a76, BCM2712)
│   └── kernel: CONFIG_MMC_BCM2835, DRM_V3D, DRM_VC4, GENET, USB_DWC2
│   └── firmware: start4.elf, fixup4.dat, RPi bootloader
├── Motorola G6+ (cortex-a53, SDM630)
│   └── kernel: Qualcomm DTS, lk2nd bootloader
├── Motorola G72 (cortex-a76+a55, MT6789)
│   └── kernel: MediaTek DTS, zatvoreni driveri
└── MKS Pi (cortex-a53, RK3328)
    └── kernel: Rockchip DTS, Mali-450
```

Raboten potok:
1. Podgotviam base template v QEMU (tozi image)
2. Klonirame image-a za konkretno device
3. Kompilirame device-specific kernel
4. dd na SD karta / fastboot flash

## Sledvashti stypki

- [x] Kernel kompilacia (6.19.10 cross-compiled)
- [x] fstab, hostname, serial konzola, DHCP
- [x] QEMU boot — RABOTI! (2026-03-28)
- [ ] emerge-webrsync + bazovi paketi (vim, ssh, etc)
- [ ] make.conf: CFLAGS, distcc, MAKEOPTS
- [ ] RPi 5 kernel config (BCM2712 driveri)
- [ ] dd na SD karta za RPi 5
- [ ] Motorola kernel port
