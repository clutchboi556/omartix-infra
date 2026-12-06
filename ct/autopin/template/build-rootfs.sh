#!/bin/bash
# Build an Artix dinit rootfs for the autopin LXC, rootless (runs inside unshare).
set -euo pipefail
B=${AUTOPIN_BUILD:-$HOME/autopin-build} R=$B/root
mkdir -p "$R"/var/lib/pacman "$R"/proc "$R"/dev "$R"/etc/pacman.d "$B"/cache
cp /etc/pacman.d/mirrorlist "$B"/mirrorlist
cat >"$B"/pacman.conf <<CONF
[options]
Architecture = auto
ParallelDownloads = 7
SigLevel = Required DatabaseOptional
LocalFileSigLevel = Optional
[system]
Include = $B/mirrorlist
[world]
Include = $B/mirrorlist
[galaxy]
Include = $B/mirrorlist
CONF
mount -t proc proc "$R"/proc
mount --rbind /dev "$R"/dev
G=$R/etc/pacman.d/gnupg
pacman-key --gpgdir "$G" --init >/dev/null 2>&1
pacman-key --gpgdir "$G" --populate artix >/dev/null 2>&1
pacman -r "$R" --config "$B"/pacman.conf --gpgdir "$G" --cachedir "$B"/cache \
  -Sy --noconfirm --needed \
  base dinit dinit-rc elogind-dinit openssh-dinit cronie-dinit dhcpcd-dinit \
  git base-devel sudo nano less which bubblewrap jq ripgrep nodejs npm zstd \
  quickshell artix-archlinux-support
cp /etc/pacman.d/mirrorlist "$R"/etc/pacman.d/mirrorlist
echo "pacman done: $(ls "$R"/var/lib/pacman/local | wc -l) packages"
