#!/usr/bin/env bash
# unmount-netscaler.sh — reverse of mount-netscaler.sh
set -euo pipefail

MNT="/mnt/netscaler"

# Unmount innermost first
umount "$MNT/flash" "$MNT/proc" "$MNT/var" 2>/dev/null || true
umount "$MNT"

# Detach the nbd devices
qemu-nbd -d /dev/nbd0
qemu-nbd -d /dev/nbd1

echo "Unmounted and detached."
