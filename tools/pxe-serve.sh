#!/bin/bash
# pxe-serve.sh — PXE boot environment for RPi5 in tmux
#
# Tmux session "pxe" with 3 windows:
#   0:eth0    — interface setup + static ARP
#   1:tftpd   — tftp server (foreground)
#   2:tcpdump — DHCP/TFTP packet monitor
#
# DHCP: uses system dhcpd (/etc/init.d/dhcpd), not managed here.
# Config: /etc/dhcp/dhcpd.conf
#
# Run as root on st.
# Usage: bash pxe-serve.sh [interface]

set -e

IFACE="${1:-eth0}"
IP="10.254.239.1"
RPI5_IP="10.254.239.10"
RPI5_MAC="88:a2:9e:08:f3:7c"
BASEDIR="$(cd "$(dirname "$0")" && pwd)"
TFTP_ROOT="/tftpboot"
SESSION="pxe"

# Check
[ "$(id -u)" = "0" ] || { echo "ERROR: Must run as root"; exit 1; }
command -v tmux >/dev/null || { echo "ERROR: tmux not found"; exit 1; }

# Kill old session
tmux kill-session -t "$SESSION" 2>/dev/null || true

# Stop old tftpd
killall in.tftpd 2>/dev/null || true
rc-service in.tftpd stop 2>/dev/null || true

# Deploy TFTP files
echo "=== Deploying TFTP ==="
bash "$BASEDIR/deploy-tftp.sh"

# --- Create tmux session ---
tmux new-session -d -s "$SESSION" -n eth0

# Window 0: eth0 — setup interface + static ARP
tmux send-keys -t "$SESSION:eth0" "ip link set $IFACE up" Enter
sleep 0.3
tmux send-keys -t "$SESSION:eth0" "ip addr flush dev $IFACE" Enter
sleep 0.3
tmux send-keys -t "$SESSION:eth0" "ip addr add ${IP}/24 dev $IFACE" Enter
sleep 0.3
tmux send-keys -t "$SESSION:eth0" "arp -s $RPI5_IP $RPI5_MAC 2>/dev/null; echo 'static ARP: $RPI5_IP -> $RPI5_MAC'" Enter
sleep 0.3
tmux send-keys -t "$SESSION:eth0" "ip addr show dev $IFACE" Enter
tmux send-keys -t "$SESSION:eth0" "echo '=== $IFACE: $IP/24 ready ==='" Enter

# Window 1: tftpd (foreground, standalone, no chroot)
tmux new-window -t "$SESSION" -n tftpd
sleep 0.3
tmux send-keys -t "$SESSION:tftpd" "/usr/sbin/in.tftpd -L -v -v -s $TFTP_ROOT &" Enter
sleep 0.3
tmux send-keys -t "$SESSION:tftpd" "tail -f /var/log/messages | grep -i tftp" Enter

# Window 2: tcpdump
tmux new-window -t "$SESSION" -n tcpdump
sleep 0.3
tmux send-keys -t "$SESSION:tcpdump" "tcpdump -i $IFACE -n -v port 67 or port 68 or port 69" Enter

echo ""
echo "=== PXE ready! ==="
echo "  tmux attach -t $SESSION"
echo "  0:eth0    — interface $IP/24 + static ARP"
echo "  1:tftpd   — serving $TFTP_ROOT (foreground, verbose)"
echo "  2:tcpdump — DHCP+TFTP monitor"
echo ""
echo "  DHCP: /etc/init.d/dhcpd restart"
echo ""
echo "Boot RPi5 now!"
