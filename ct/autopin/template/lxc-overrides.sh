#!/bin/sh
# dinit-rc assumes real hardware. In an LXC these early services cannot work
# (the host owns the root mount, fsck, the clock, udev, modules and swap), so
# shadow them in /etc/dinit.d, which dinit searches before /usr/lib/dinit.d.
set -e
d=/etc/dinit.d
hdr='# omarchy-artix autopin LXC: no-op in a container (see /usr/lib/dinit.d for the real one)'
for s in root-ro fsck-root fsck hwclock udevd-early udevd udev-trigger udev-settle kmod-static-nodes modules swap binfmt dmesg hostname sysctl random-seed; do
  printf '%s\ntype = internal\n' "$hdr" >"$d/$s"
done
# keep starts-rwfs: it is what tells dinit the root is writable (control socket, log)
printf '%s\ntype = internal\noptions = starts-rwfs\n' "$hdr" >"$d/early-root-rw.target"
# no udev in a container, so dhcpcd must not wait for it
grep -q ^nodev /etc/dhcpcd.conf || printf "\n# omarchy-artix autopin LXC: no udev in a container\nnodev\n" >>/etc/dhcpcd.conf
ls $d | paste -sd' '
