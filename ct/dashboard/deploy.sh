#!/bin/bash
# Install or update the dashboard's code and config in its container.
#   ct/dashboard/deploy.sh [CTID]
# Code comes from the omartix-dashboard checkout ($DASHBOARD_SRC). The boxes
# list comes from DASHBOARD_BOXES in site/inventory.env. The first deploy sets
# a generated password for user "omartix" and saves it in site/dashboard-password.
source "$(dirname "$0")/../../lib/common.sh"
HERE=$(cd "$(dirname "$0")" && pwd)
CTID=${1:-$DASHBOARD_CTID}
SRC=${DASHBOARD_SRC:-$HOME/Projects/omartix-dashboard}
[[ -f $SRC/dashboard/server.py ]] || die "missing $SRC/dashboard/server.py (set DASHBOARD_SRC)"
ct_exists "$CTID" || die "no CT $CTID; run ct/dashboard/create.sh first"

say "copying code from $SRC"
for f in server.py collect.py alpmdb.py; do
  ct_put "$CTID" /opt/omartix-dashboard/$f 644 root:root <"$SRC/dashboard/$f"
done
ct_run "$CTID" <<<'install -d -m 755 /opt/omartix-dashboard/static'
for f in "$SRC"/dashboard/static/*; do
  ct_put "$CTID" "/opt/omartix-dashboard/static/$(basename "$f")" 644 root:root <"$f"
done

say "config"
# DASHBOARD_BOXES: "name=user@host[:notify] ..."
boxes=$(python3 - "$DASHBOARD_BOXES" <<'EOF'
import json, sys
out = []
for item in sys.argv[1].split():
    name, _, rest = item.partition("=")
    host, _, flag = rest.partition(":")
    out.append({"name": name, "host": host, "notify": flag == "notify"})
print(json.dumps(out))
EOF
)
sed -e "s|@GITHUB_OWNER@|$GITHUB_OWNER|" -e "s|@BOXES@|$boxes|" "$HERE/files/config.json.in" |
  ct_put "$CTID" /etc/omartix-dashboard/config.json 644 root:root
ct_put "$CTID" /etc/systemd/system/omartix-dashboard.service 644 root:root <"$HERE/files/omartix-dashboard.service"

pwfile=$INFRA/site/dashboard-password
if [[ $CTID == "$DASHBOARD_CTID" ]] && ! ct_run "$CTID" <<<'test -s /var/lib/omartix-dashboard/auth'; then
  if [[ ! -s $pwfile ]]; then
    (umask 077; head -c 18 /dev/urandom | base64 | tr '+/' '-_' >"$pwfile")
    say "generated a password, saved in $pwfile"
  fi
  pve "pct exec $CTID -- su -s /bin/sh dashboard -c 'python3 /opt/omartix-dashboard/server.py --config /etc/omartix-dashboard/config.json --set-password omartix'" <"$pwfile"
elif [[ $CTID != "$DASHBOARD_CTID" ]]; then
  warn "test copy: set a password yourself (server.py --set-password USER, as user dashboard)"
fi

ct_run "$CTID" <<'EOF'
set -e
systemctl daemon-reload
systemctl enable omartix-dashboard >/dev/null 2>&1
systemctl restart omartix-dashboard
sleep 2
systemctl is-active omartix-dashboard
EOF
ip=$(ct_run "$CTID" <<<'ip -4 -o addr show eth0 | awk "{print \$4}" | cut -d/ -f1')
say "dashboard: http://$ip/  (user omartix, password in $pwfile)"
