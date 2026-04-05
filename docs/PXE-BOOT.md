# RPi5 PXE Boot Setup

## Overview

RPi5 boots over network from st (10.254.239.1) via DHCP + TFTP.

## Components on st

### DHCP — ISC dhcpd

Config: `/etc/dhcp/dhcpd.conf`

```
subnet 10.254.239.0 netmask 255.255.255.0 {
  range 10.254.239.100 10.254.239.199;
  next-server 10.254.239.1;
  option tftp-server-name "10.254.239.1";
  option routers 10.254.239.1;
  filename "rpi5/start4.elf";
  default-lease-time 300;
  max-lease-time 600;
  always-broadcast on;
}

host rpi5 {
  hardware ethernet 88:a2:9e:08:f3:7c;
  fixed-address 10.254.239.10;
  next-server 10.254.239.1;
  option tftp-server-name "10.254.239.1";
  filename "rpi5/start4.elf";
}
```

Key options:
- `option tftp-server-name` (option 66) — RPi5 firmware needs this, not just `next-server`
- `option routers` — RPi5 firmware waits for gateway option
- `always-broadcast on` — OFFER must be broadcast, RPi5 has no IP yet to receive unicast
- `fixed-address` + static ARP — consistent IP for RPi5

Static ARP (required):
```bash
arp -s 10.254.239.10 88:a2:9e:08:f3:7c
```

### TFTP — tftp-hpa

```bash
/usr/sbin/in.tftpd -L -v -v /tftpboot
```

- `-L` = foreground (standalone, no inetd)
- `-v -v` = verbose logging
- NO `-s` (no chroot) — RPi5 firmware requests paths relative to TFTP root
- Files in `/tftpboot/rpi5/`: start4.elf, fixup4.dat, config.txt, cmdline.txt, kernel_2712.img, bcm2712-rpi-5-b.dtb

### Firewall

eth0 must be open for DHCP (67/68) + TFTP (69):
```bash
iptables -I INPUT 1 -i eth0 -j ACCEPT
```

Or stop firewall entirely during testing:
```bash
/etc/init.d/iptables stop
```

## Network

- st eth0: 10.254.239.1/24
- RPi5: 10.254.239.10 (fixed DHCP)
- Direct cable st ↔ RPi5 (no switch needed, Auto-MDI/X)
- eth0 must NOT be in a bridge (br0)

## RPi5 EEPROM

BOOT_ORDER controls boot sequence. Default is 0xf4 (SD only).

### Change BOOT_ORDER for PXE

Tool: `tools/prepare-pxe-sd.sh /dev/mmcblk0p1`

Downloads RPi5 EEPROM firmware, applies config, writes to SD:
- `BOOT_ORDER=0xf21` (network first, then SD)
- `TFTP_IP=10.254.239.1`
- `BOOT_UART=1` (serial debug)

After SD boot: RPi5 flashes EEPROM (LED blinks green, `recovery.bin` renamed to `RECOVERY.000`), reboots with new config.

### Manual boot mode

Press SPACE during boot → menu:
- 0: default
- 1: SD
- 2: NETWORK
- 3: USB-MSD

## Boot files (TFTP)

Deployed by `tools/deploy-tftp.sh` to `/tftpboot/rpi5/`:

| File | Source | Description |
|------|--------|-------------|
| start4.elf | boot-files/ | RPi5 firmware (first file loaded) |
| fixup4.dat | boot-files/ | Firmware fixup |
| config.txt | boot-files/ | Boot config (stripped `kernel=` line) |
| cmdline.txt | boot-files/ | Kernel command line |
| kernel_2712.img | Image-rpi5 | Kernel (renamed for RPi5 convention) |
| bcm2712-rpi-5-b.dtb | project root | Device tree blob |

## Tools

| Script | Where | What |
|--------|-------|------|
| `tools/pxe-serve.sh [iface]` | st, root | tmux session: eth0 setup, dhcpd, tftpd, tcpdump |
| `tools/prepare-pxe-sd.sh /dev/sdX1` | st, root | Flash EEPROM via SD for PXE boot |
| `tools/deploy-tftp.sh` | st, root | Copy boot files to /tftpboot/rpi5/ |
| `tools/dhcpd-rpi5.conf` | — | DHCP config (standalone, for pxe-serve.sh) |

## Lessons learned

1. RPi5 firmware needs `option tftp-server-name` (DHCP option 66), not just `next-server` (siaddr)
2. RPi5 firmware needs `option routers` or it stalls waiting for gateway
3. DHCP OFFER must be broadcast (`always-broadcast on`) — RPi5 has no IP before DHCP completes
4. Static ARP needed for fixed-address to work with unicast
5. eth0 must not be in a bridge — remove from br0 first
6. iptables INPUT policy DROP blocks DHCP/TFTP — add eth0 ACCEPT rule
7. tftpd without `-s` (chroot) works better — RPi5 requests paths as-is
8. RPi5 UART is 3.3V TTL only — 5V will damage GPIO. Pin 6 = GND (not Pin 2/4 which are 5V)

## RPi5 MAC

`88:a2:9e:08:f3:7c`
