#!/bin/bash
# pxe-serve.sh — start PXE environment for RPi5 in tmux
#
# Sets up eth0, dhcpd, tftpd in a tmux session.
# Run as root on st.
#
# Usage: bash pxe-serve.sh [interface]
#   default interface: eth0

set -e

IFACE="${1:-eth0}"
IP="10.254.239.1"
BASEDIR="$(cd "$(dirname "$0")" && pwd)"
DHCPD_CONF="$BASEDIR/dhcpd-rpi5.conf"
TFTP_ROOT="/tftpboot"
SESSION="pxe"

# Check
[ "$(id -u)" = "0" ] || { echo "ERROR: Must run as root"; exit 1; }
[ -f "$DHCPD_CONF" ] || { echo "ERROR: $DHCPD_CONF not found"; exit 1; }
command -v tmux >/dev/null || { echo "ERROR: tmux not found"; exit 1; }

# Kill old session if exists
tmux kill-session -t "$SESSION" 2>/dev/null || true

# Setup interface
echo "=== Setting up $IFACE ==="
ip link set "$IFACE" up
ip addr flush dev "$IFACE"
ip addr add "${IP}/24" dev "$IFACE"
echo "  $IFACE: $IP/24"

# Deploy TFTP files
echo "=== Deploying TFTP ==="
bash "$BASEDIR/deploy-tftp.sh"

# Stop system services if running
/etc/init.d/dhcpd stop 2>/dev/null || true
# in.tftpd is inetd-based, use rc-service

# Fix PID dir
mkdir -p /var/run/dhcp

# Start tmux session
echo "=== Starting tmux session: $SESSION ==="

tmux new-session -d -s "$SESSION" -n dhcpd \
  "echo '=== dhcpd on $IFACE ==='; dhcpd -f -cf $DHCPD_CONF $IFACE 2>&1; exec bash"

tmux new-window -t "$SESSION" -n tftpd \
  "echo '=== tftpd serving $TFTP_ROOT ==='; rc-service in.tftpd start; tail -f /var/log/messages 2>/dev/null || exec bash"

tmux new-window -t "$SESSION" -n monitor \
  "echo '=== tcpdump on $IFACE ==='; tcpdump -i $IFACE -n -v port 67 or port 68 or port 69 2>&1; exec bash"

echo ""
echo "=== PXE ready! ==="
echo "  tmux attach -t $SESSION"
echo "  Window 0: dhcpd"
echo "  Window 1: tftpd"
echo "  Window 2: tcpdump monitor"
echo ""
echo "Boot RPi5 now!"
