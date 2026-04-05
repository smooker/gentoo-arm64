# gentoo-arm64

RPi5 Gentoo ARM64 project — kernel, initramfs, QEMU, cross-compile tooling.

## Git

Dual remotes:
- origin = ntr-git:repos/gentoo-arm64.git (private, no LFS)
- github = github-gentoo-arm64:smooker/gentoo-arm64.git (public, LFS for sources/*.tar.xz)

Push aliases: `git push-ntr` (skips LFS), `git push-github` (with LFS)

## Build machine

shp (10.15.0.16) — 14 cores, crossdev `aarch64-unknown-linux-musl-gcc` installed.
All cross-compilation on shp. NEVER compile in QEMU.

## Kernel

- linux-6.19.10, monolithic (CONFIG_MODULES=n, all =y)
- Cross-compiled on shp with `build-rpi5-on-shp.sh` (~9 min)
- Out-of-tree: `O=build-rpi5/`, source stays clean
- QEMU: `qemu-rpi5.sh`, TCG thread=multi MANDATORY (10x speedup), ttyAMA0

## Initramfs — IN PROGRESS

Goal: busybox (static) + nbd-client (static) + init script → NBD root boot

### busybox — DONE
- busybox-1.37.0, static aarch64-musl, nbd-client applet DISABLED (intentional — busybox nbd-client is too limited for production use, we build standalone nbd-client instead)
- Also disabled: CONFIG_TC (broken musl cross), CONFIG_SHA1_HWACCEL (x86 only)
- Built on shp: `~/gentoo-arm64/src/busybox-1.37.0/busybox`
- ELF 64-bit ARM aarch64, statically linked, stripped

### nbd-client — IN PROGRESS
- nbd-3.27.0 cross-compile for aarch64-musl on shp
- Working x86 static build in `tmp/src_ro/nbd/` (138KB, musl-gcc, --without-gnutls --without-libnl)
- **nbd-3.27.0 bug (CONFIRMED)**: `persist_mode_main()` definition at line 1102 is inside `#if HAVE_NETLINK` (939-1205), but the CALL at line 1713 `if (netlink) { ... persist_mode_main() }` has NO `#if HAVE_NETLINK` guard. With `--without-libnl` (`HAVE_NETLINK=0`), definition is skipped but call compiles → implicit declaration error. **Fix**: `build-nbd-aarch64.sh` applies patch adding `#if HAVE_NETLINK` / `#endif` around lines 1713-1727.
- crossdev pkg-config wrapper nukes PKG_CONFIG_PATH — bypass by passing GLIB_CFLAGS/GLIB_LIBS manually
- Build script: `build-nbd-aarch64.sh` (run on shp, builds zlib+libffi+pcre2+glib+nbd)
- Deploy script: `deploy-nbd-build.sh` (scp tarballs+script to shp)
- Risk: glib meson cross-compile needs libffi aarch64 — included in build script
- NEXT: smooker runs deploy + build on shp, scp result back

### init script — DONE
- `initramfs/init`: DHCP-driven boot selection via option 17 (root-path)
- DHCP root-path `nbd:SERVER:PORT:EXPORT` → NBD root boot
- No root-path or no `nbd:` prefix → local boot from SD (`/dev/mmcblk0p2`)
- Kernel cmdline overrides: `boot=nbd`, `boot=local`, `nbd_server=`, `local_root=`
- `mk-initramfs.sh` packs `initramfs.cpio.gz` (busybox + nbd-client + init + symlinks)
- **Embedded in kernel**: `CONFIG_INITRAMFS_SOURCE` in `build-rpi5-on-shp.sh` points to `initramfs.cpio.gz`, no separate file needed at boot

## Build principles

- **NO pkg-config** — crossdev pkg-config nukes paths. All deps use explicit CFLAGS/LDFLAGS with direct include/lib paths relative to SYSROOT.
- **nbd-3.27.0 needs source patch** — `persist_mode_main` call at line 1713 lacks `#if HAVE_NETLINK` guard (upstream bug). Build script patches automatically.
- **Static only** — all deps built --enable-static --disable-shared, final link with -all-static.

## Workflow

1. Claude edits scripts locally
2. `deploy-shp.sh` — copies ALL build files to shp (scripts, initramfs, configs, tarballs)
3. smooker runs on shp: `build-rpi5-on-shp.sh` (kernel) or `build-nbd-aarch64.sh` (nbd-client)
4. scp results back to st

## Key scripts

- `deploy-shp.sh` — deploy everything to shp (SINGLE entry point)
- `build-rpi5-on-shp.sh` — cross-compile kernel on shp (embeds initramfs.cpio.gz)
- `build-nbd-aarch64.sh` — cross-compile nbd-client + deps on shp
- `mk-initramfs.sh` — pack initramfs.cpio.gz from initramfs/ dir (run locally)

## TODO — RPi5 boot debug

- [ ] Get USB-to-serial adapter (3.3V TTL, GPIO 14/15, ttyAMA10 115200)
- [ ] Verify new kernel (with SIMPLEDRM) actually on SD — fix-sd-boot.sh copies from boot partition, not project dir!
- [ ] EEPROM BOOT_ORDER=f4 has no network(2) — add 2 for PXE: `BOOT_ORDER=0xf21`
- [ ] If HDMI still black with SIMPLEDRM: try earlycon=pl011,0x107d001000 in cmdline.txt

## Known issues

- Write tool produces CRLF — always `sed -i 's/\r$//'` after writing
- deploy2shp.sh copies: build-busybox.sh, build-nbd-client.sh, busybox tarball
- docs/NBD_BUILD.md has x86 build reference (from ~/src/nbd/ on shp)
