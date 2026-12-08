#!/bin/bash
# Build the omartix dashboard container (CT 120) on pve2.
#   ct/dashboard/create.sh [CTID]
# A CTID other than the inventory one builds a test copy with its own MAC.
# Then: ct/dashboard/deploy.sh (code + config), box/dashboard-authorize.sh per box.
source "$(dirname "$0")/../../lib/common.sh"
CTID=${1:-$DASHBOARD_CTID}

ct_exists "$CTID" && die "CT $CTID already exists; destroy it first or pass another id"

tmpl=$(pve_template '^debian-13-standard_.*_amd64\.tar\.zst$')
net="name=eth0,bridge=$PVE_BRIDGE,firewall=1,ip=dhcp,type=veth"
[[ $CTID == "$DASHBOARD_CTID" && -n ${DASHBOARD_MAC:-} ]] && net+=",hwaddr=$DASHBOARD_MAC"
say "creating CT $CTID from $tmpl"
pve "pct create $CTID $tmpl \
  --hostname omartix-dashboard --cores 2 --memory 1024 --swap 512 \
  --rootfs $PVE_STORAGE:8 \
  --net0 $net \
  --unprivileged 1 --features nesting=1 --onboot 1 \
  --ssh-public-keys /dev/stdin \
  --description 'omartix dashboard: version matrix, mirror, CI, boxes; buttons dispatch workflows. Built by omartix-infra.'" \
  <"$AUTHORIZED_KEYS_FILE"
pve "pct start $CTID"
say "waiting for network"
ct_run "$CTID" <<'EOF'
for i in $(seq 60); do getent hosts deb.debian.org >/dev/null && exit 0; sleep 2; done
echo "no network after 2 min" >&2; exit 1
EOF

say "installing packages, user, data dir and ssh keys"
ct_run "$CTID" <<'EOF'
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -yq python3 openssh-client ca-certificates
id dashboard >/dev/null 2>&1 || useradd --system --home-dir /var/lib/omartix-dashboard --shell /usr/sbin/nologin dashboard
install -d -o dashboard -g dashboard -m 700 /var/lib/omartix-dashboard /var/lib/omartix-dashboard/ssh
install -d -m 755 /opt/omartix-dashboard /etc/omartix-dashboard
cd /var/lib/omartix-dashboard/ssh
for k in report notify; do
  [[ -f ${k}_ed25519 ]] || su -s /bin/sh dashboard -c "ssh-keygen -q -t ed25519 -N '' -C omartix-dashboard-$k -f ${k}_ed25519"
done
EOF

mac=$(pve "pct config $CTID" | sed -n 's/.*hwaddr=\([0-9A-Fa-f:]*\).*/\1/p')
ip=$(ct_run "$CTID" <<<'ip -4 -o addr show eth0 | awk "{print \$4}" | cut -d/ -f1')
say "CT $CTID up at $ip (MAC $mac)"
if [[ $CTID == "$DASHBOARD_CTID" && -z ${DASHBOARD_MAC:-} ]]; then
  warn "record DASHBOARD_MAC=$mac in site/inventory.env so a rebuild keeps the lease"
fi
cat <<EOF
Next:
  ct/dashboard/deploy.sh $CTID                 # code, config, password, service
  box/dashboard-authorize.sh $CTID HOST [notify]  # per box (report key; notify key too if 'notify')
  GitHub token for the buttons: see the dashboard README.
EOF
