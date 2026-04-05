#!/bin/bash
# Setup Gentoo ARM64 musl disk image za QEMU boot
# Izpylniava se kato root: su -c "./setup-image.sh"

BASEDIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$BASEDIR/mnt/root"
EFI="$BASEDIR/mnt/efi"

echo "=== Setup Gentoo ARM64 image ==="

# 1. Kernel
if [ -f "$ROOT/boot/Image" ]; then
    echo "[OK] Kernel Image nameren"
else
    echo "[!!] Niama kernel v /boot/Image!"
    exit 1
fi

# 2. fstab
cat > "$ROOT/etc/fstab" << 'EOF'
# /etc/fstab — Gentoo ARM64 musl QEMU
/dev/vda2    /        ext4    defaults,noatime    0 1
/dev/vda1    /boot    vfat    defaults            0 2
EOF
echo "[OK] fstab zapisano"

# 3. Root parola (prazna za test)
sed -i 's|^root:[^:]*:|root::|' "$ROOT/etc/shadow"
echo "[OK] Root parola mahnat (prazen login)"

# 4. Hostname
echo "gentoo-arm64" > "$ROOT/etc/hostname"
echo "[OK] Hostname: gentoo-arm64"

# 5. Serial konzola za QEMU (-nographic)
# Dobavi ttyAMA0 kym inittab
if ! grep -q ttyAMA0 "$ROOT/etc/inittab" 2>/dev/null; then
    echo "s0:12345:respawn:/sbin/agetty -L 115200 ttyAMA0 vt100" >> "$ROOT/etc/inittab"
    echo "[OK] Serial konzola ttyAMA0 dobavena v inittab"
else
    echo "[OK] ttyAMA0 veche v inittab"
fi

# 6. Mrezha (DHCP na eth0)
mkdir -p "$ROOT/etc/init.d"
if [ ! -e "$ROOT/etc/init.d/net.eth0" ]; then
    ln -s net.lo "$ROOT/etc/init.d/net.eth0"
    echo "[OK] net.eth0 symlink sydaden"
else
    echo "[OK] net.eth0 veche syshtestvuva"
fi

cat > "$ROOT/etc/conf.d/net" << 'EOF'
config_eth0="dhcp"
EOF
echo "[OK] eth0 DHCP konfigurirano"

# 7. OpenRC default runlevel
for svc in net.eth0; do
    if [ -d "$ROOT/etc/runlevels/default" ]; then
        ln -sf "/etc/init.d/$svc" "$ROOT/etc/runlevels/default/$svc" 2>/dev/null
    fi
done
echo "[OK] net.eth0 dobaven v default runlevel"

# 8. DNS
cat > "$ROOT/etc/resolv.conf" << 'EOF'
nameserver 10.0.2.3
EOF
echo "[OK] resolv.conf (QEMU user-mode DNS)"

echo ""
echo "=== GOTOVO! ==="
echo "QEMU boot komanda:"
echo ""
echo "qemu-system-aarch64 \\"
echo "  -machine virt -cpu cortex-a76 -smp 4 -m 2G \\"
echo "  -kernel $ROOT/boot/Image \\"
echo "  -append \"root=/dev/vda2 console=ttyAMA0\" \\"
echo "  -drive file=$BASEDIR/gentoo-arm64.img,format=raw,if=virtio \\"
echo "  -netdev user,id=net0,hostfwd=tcp::2222-:22 \\"
echo "  -device virtio-net-device,netdev=net0 \\"
echo "  -nographic"
