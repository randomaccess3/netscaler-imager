#!/usr/bin/env bash
# mount-netscaler.sh — mount NetScaler da0/md0 raw disk images read-only
#
# Layout (Citrix NSVPX):
#   md0.img  = RAM disk, the root filesystem        -> /mnt/netscaler
#   da0.img  = persistent disk:
#     nbd0p1 -> /mnt/netscaler/flash
#     nbd0p5 -> /mnt/netscaler/proc
#     nbd0p8 -> /mnt/netscaler/var
#
# Usage:
#   sudo ./mount-netscaler.sh <da0.img> <md0.img>
#   sudo ./mount-netscaler.sh umount
set -euo pipefail

MNT="/mnt/netscaler"
MOUNT_OPTS="-t ufs -o loop,ro,ufstype=ufs2"

if [[ "${1:-}" == "umount" ]]; then
    umount "$MNT/flash" "$MNT/proc" "$MNT/var" "$MNT"
    qemu-nbd -d /dev/nbd0
    qemu-nbd -d /dev/nbd1
    echo "Unmounted."
    exit 0
fi

[[ $# -eq 2 ]] || { echo "Usage: $0 <da0.img> <md0.img> | umount" >&2; exit 1; }
DA0="$1"
MD0="$2"

for f in "$DA0" "$MD0"; do
    [[ -f "$f" ]] || { echo "ERROR: $f not found" >&2; exit 1; }
done

# Kernel modules
modprobe nbd max_part=16
modprobe ufs

# Mount points (flash/proc/var live under the md0 root)
mkdir -p "$MNT/flash" "$MNT/proc" "$MNT/var"

# Attach both images read-only
qemu-nbd -r -c /dev/nbd0 "$DA0"   # persistent disk
qemu-nbd -r -c /dev/nbd1 "$MD0"   # RAM disk

# Root from md0
mount $MOUNT_OPTS /dev/nbd1      "$MNT"

# Persistent partitions from da0
mount $MOUNT_OPTS /dev/nbd0p1    "$MNT/flash"
mount $MOUNT_OPTS /dev/nbd0p5    "$MNT/proc"
mount $MOUNT_OPTS /dev/nbd0p8    "$MNT/var"

echo
echo "Mounted:"
mount | grep -F "$MNT" || true
