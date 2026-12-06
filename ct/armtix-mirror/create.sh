#!/bin/bash
# Rebuild the Armtix aarch64 cross-checking mirror (CT 117) on pve2.
#   ct/armtix-mirror/create.sh [CTID]
# A CTID other than the inventory one builds a test copy with its own MAC.
# Fresh data: the first runs re-download ~40 GB and only publish repos that
# two mirrors agree on (or that you --attest); see README.md.
source "$(dirname "$0")/../../lib/common.sh"
HERE=$(cd "$(dirname "$0")" && pwd)
CTID=${1:-$MIRROR_CTID}
TOOL=$OMARCHY_ARTIX_SRC/bin/omarchy-artix-mirror

[[ -f $TOOL ]] || die "missing $TOOL (set OMARCHY_ARTIX_SRC)"
ct_exists "$CTID" && die "CT $CTID already exists; destroy it first or pass another id"

tmpl=$(pve_template '^debian-13-standard_.*_amd64\.tar\.zst$')
say "creating CT $CTID from $tmpl"
pve "pct create $CTID $tmpl \
  --hostname armtix-mirror --cores 2 --memory 1024 --swap 512 \
  --rootfs $PVE_STORAGE:$MIRROR_DISK_GB \
  --net0 $(net0_for "$CTID" "$MIRROR_CTID" "$MIRROR_MAC") \
  --unprivileged 1 --features nesting=1 --dev0 /dev/net/tun --onboot 1 \
  --ssh-public-keys /dev/stdin \
  --description 'Armtix aarch64 mirror; publishes only what all Armtix mirrors agree on (omarchy-artix-mirror). Built by omartix-infra.'" \
  <"$AUTHORIZED_KEYS_FILE"
pve "pct start $CTID"
say "waiting for network"
ct_run "$CTID" <<'EOF'
for i in $(seq 60); do getent hosts deb.debian.org >/dev/null && exit 0; sleep 2; done
echo "no network after 2 min" >&2; exit 1
EOF

say "installing packages"
ct_run "$CTID" <<'EOF'
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -yq nginx python3 curl ca-certificates logrotate cron
curl -fsSL https://pkgs.tailscale.com/stable/debian/trixie.noarmor.gpg \
  -o /usr/share/keyrings/tailscale-archive-keyring.gpg
echo 'deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/debian trixie main' \
  >/etc/apt/sources.list.d/tailscale.list
apt-get update -q
apt-get install -yq tailscale
id mirror >/dev/null 2>&1 || useradd --system --home-dir /var/lib/mirror --create-home --shell /usr/sbin/nologin mirror
install -d -o mirror -g mirror -m 755 /srv/armtix
install -o mirror -g mirror -m 644 /dev/null /var/log/armtix-mirror.log
rm -f /etc/nginx/sites-enabled/default
EOF

say "installing omarchy-artix-mirror and config"
ct_put "$CTID" /usr/local/bin/omarchy-artix-mirror 755 root:root <"$TOOL"
if [[ $CTID == "$MIRROR_CTID" ]]; then
  ct_put "$CTID" /etc/cron.d/armtix-mirror 644 root:root <"$HERE/files/cron"
else  # test copy: no hourly 40 GB sync unless you uncomment it
  sed 's/^[^#]/# test copy, disabled: &/' "$HERE/files/cron" | ct_put "$CTID" /etc/cron.d/armtix-mirror 644 root:root
fi
ct_put "$CTID" /etc/logrotate.d/armtix-mirror 644 root:root <"$HERE/files/logrotate"
ct_put "$CTID" /etc/nginx/sites-available/armtix 644 root:root <"$HERE/files/nginx-armtix"
ct_run "$CTID" <<'EOF'
set -e
ln -sf /etc/nginx/sites-available/armtix /etc/nginx/sites-enabled/armtix
nginx -t && systemctl reload nginx
systemctl enable --now tailscaled
EOF

say "CT $CTID ready. Manual steps left:"
cat <<EOF
  1. Join the tailnet (CI reaches the mirror over Tailscale as 'armtix-mirror'):
       ssh $PVE_HOST pct exec $CTID -- tailscale up --hostname armtix-mirror
     and remove the old armtix-mirror machine in the Tailscale admin first.
  2. First sync (cron does this hourly at :17; run it now to watch):
       ssh $PVE_HOST "pct exec $CTID -- su -s /bin/sh mirror -c /usr/local/bin/omarchy-artix-mirror"
  3. If only one Armtix mirror is up, nothing becomes verified until you attest
     a db hash you trust (see README.md).
EOF
