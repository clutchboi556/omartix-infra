#!/bin/bash
set -euo pipefail
B=${AUTOPIN_BUILD:-$HOME/autopin-build} R=$B/root
NAME=${TEMPLATE_NAME:-artix-dinit-autopin_$(date +%Y%m%d)_amd64.tar.zst}
echo autopin >"$R"/etc/hostname
printf '127.0.0.1 localhost\n::1 localhost\n127.0.1.1 autopin\n' >"$R"/etc/hosts
ln -sf /usr/share/zoneinfo/America/Chicago "$R"/etc/localtime
sed -i 's/^#en_US.UTF-8/en_US.UTF-8/' "$R"/etc/locale.gen
echo 'LANG=en_US.UTF-8' >"$R"/etc/locale.conf
chroot "$R" locale-gen >/dev/null
for s in sshd cronie dhcpcd getty@tty1; do ln -sf ../$s "$R"/etc/dinit.d/boot.d/$s; done
install -d -m700 "$R"/root/.ssh; install -m600 "$B"/keys "$R"/root/.ssh/authorized_keys
chroot "$R" useradd -m -s /bin/bash autopin
chroot "$R" passwd -l autopin >/dev/null
install -d -m700 -o 1000 -g 1000 "$R"/home/autopin/.ssh
install -m600 -o 1000 -g 1000 "$B"/keys "$R"/home/autopin/.ssh/authorized_keys
chroot "$R" id autopin
grep -E '^\[|^Include' "$R"/etc/pacman.conf | paste -sd' '
ls "$R"/etc/dinit.d/boot.d | paste -sd' '
rm -rf "$R"/var/cache/pacman/pkg/* ; ls -A "$R"/dev "$R"/proc | wc -l
tar --numeric-owner --xattrs -cpf - -C "$R" . | zstd -q -T0 -19 >"$B/$NAME"
ls -lh "$B/$NAME"
