# NetScaler Imager

Tools for imaging Citrix NetScaler appliances via SSH and mounting the
resulting disk images on a Linux host for read-only inspection.

## Features

- Images `/dev/da0` and `/dev/md0` (or select individually)
- In-place progress bar with percentage and transfer size
- Supports password or certificate-based SSH authentication
- Timestamped log file for each run
- Host-side mount/unmount scripts for the resulting images
- No credentials stored in the scripts

## Requirements

### For imaging

- Python 3.10+
- SSH client available on PATH
- Network access to the NetScaler management interface

### For mounting

- Linux (Ubuntu) with kernel modules `nbd` and `ufs` (stock)
- `qemu-nbd` — `sudo apt install qemu-utils`

## Imaging

Stream the appliance's disks to local raw images over SSH:

```bash
# Image both disks (SSH will prompt for password)
python netscaler_imager.py --host 10.0.0.1

# Use an SSH key and specify output directory
python netscaler_imager.py --host ns.example.com --cert ~/.ssh/id_rsa -o /backups

# Image only da0 with a custom user and port
python netscaler_imager.py --host 10.0.0.1 --disks da0 --user admin --port 2222
```

### Options

| Flag | Description | Default |
|------|-------------|---------|
| `--host` | NetScaler IP or hostname | *(required)* |
| `--user`, `-u` | SSH username | `nsroot` |
| `--port`, `-p` | SSH port | `22` |
| `--cert`, `-c` | Path to SSH private key | *(password prompt)* |
| `--disks`, `-d` | Disks to image: `da0`, `md0`, or `both` | `both` |
| `-o`, `--output` | Output directory | `.` (current dir) |

### Output

- `da0.img` — persistent disk (~20 GB)
- `md0.img` — RAM disk (~400 MB)
- `netscaler_imager_YYYYMMDD_HHMMSS.log` — detailed log of the session

Raw images, with the 6-byte header and trailer from the SSH stream
stripped.

### How it works

1. Connects via SSH to query disk sizes for progress tracking
2. Streams each disk using `dd` over SSH
3. Strips the 6-byte header and 6-byte trailer from the raw stream
4. Writes the image to the local output directory
5. Displays a live progress bar during transfer

## Repairing a DA0 image

This repair is only needed when importing the DA0 image into Autopsy.
The [mounting script](#mounting) works directly with the original `da0.img`;
no repair is needed before mounting. See
[NetScaler Imaging and Mounting](https://thinkdfir.com/2026/11/30/netscaler-imaging-and-mounting/)
for the full walkthrough.

For Autopsy, use `repair_da0.py` to remove the first 32,256 bytes of the image:

```bash
python repair_da0.py da0.img                 # Write da0.repaired.img (default)
python repair_da0.py --backup-copy da0.img   # Same as the default
python repair_da0.py --fix-in-place da0.img  # Replace da0.img
```

Copy mode leaves the original unchanged and refuses to overwrite an existing
repaired copy. In-place mode writes a temporary file beside the image before
replacing it, so it needs enough free space for the repaired image. Files
smaller than 32,256 bytes are rejected.

## Mounting

Mount the imaged disks read-only under `/mnt/netscaler`:

```bash
sudo ./mount-netscaler.sh /path/to/da0.img /path/to/md0.img
```

Disk layout (Citrix NSVPX):

| device    | image     | mounted at            | what it is          |
|-----------|-----------|-----------------------|---------------------|
| `/dev/nbd1`   | `md0.img` | `/mnt/netscaler`      | RAM disk, root fs   |
| `/dev/nbd0p1` | `da0.img` | `/mnt/netscaler/flash`| persistent disk     |
| `/dev/nbd0p5` | `da0.img` | `/mnt/netscaler/proc` | persistent disk     |
| `/dev/nbd0p8` | `da0.img` | `/mnt/netscaler/var`  | persistent disk     |

What the script does:

1. `modprobe nbd max_part=16` (partition scanning) and `modprobe ufs`
2. `mkdir -p /mnt/netscaler/{flash,proc,var}`
3. Attaches the images read-only:
   `qemu-nbd -r -c /dev/nbd0 <da0.img>` and
   `qemu-nbd -r -c /dev/nbd1 <md0.img>`
4. Mounts each with `mount -t ufs -o loop,ro,ufstype=ufs2`

Everything is mounted `ro`, so the images can't be modified by the
mount.

### Troubleshooting

- `special device /dev/nbdX does not exist` — check the device name
  (run `lsblk` to see what the kernel found).
- `unknown filesystem type 'ufs'` — `modprobe ufs` didn't load; check
  `dmesg | tail`.
- `mount: wrong fs type, bad superblock` — the UFS origin isn't at
  byte 0 of that device; compute the offset and use
  `losetup -o <offset> --sizelimit <size>`.
- `nbd: no free devices` — detach leftovers first
  (`qemu-nbd -d /dev/nbd0` / `nbd1`) or reboot.

## Unmounting

Reverse the mount and detach the nbd devices:

```bash
sudo ./unmount-netscaler.sh
```

Unmounts `flash`/`proc`/`var` then the root, then
`qemu-nbd -d /dev/nbd0` and `/dev/nbd1`.

## Security

- No passwords or keys are stored in the scripts
- SSH key can be provided via `--cert`; otherwise SSH prompts interactively
- Mounts are always read-only
- `.gitignore` excludes keys, logs, and image files from version control
