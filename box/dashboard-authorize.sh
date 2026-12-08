#!/bin/bash
# Let the omartix dashboard (CT 120) read a box's pacman state, and optionally
# put notifications on its desktop. Run from the workstation:
#   box/dashboard-authorize.sh CTID USER@HOST [notify]
#   box/dashboard-authorize.sh CTID USER@HOST --remove
# Installs ~/.local/bin/omartix-dashboard-report on the box and adds forced-
# command keys to ~/.ssh/authorized_keys (restricted to the LAN):
#   report key -> omartix-dashboard-report (read-only, writes nothing)
#   notify key -> /usr/bin/omarchy-artix-notify-recv (a toast, nothing else)
# No sudo: everything is in the login user's home.
source "$(dirname "$0")/../lib/common.sh"
CTID=$1 HOST=$2 MODE=${3:-}
SRC=${DASHBOARD_SRC:-$HOME/Projects/omartix-dashboard}
FROM=${DASHBOARD_FROM:-192.168.50.0/24}
h=${HOST#*@}
if [[ ${HOST%@*} == "$USER" ]] && ip -4 -o addr | grep -q " inet $h/"; then
  bssh() { bash -c "$1"; }  # this machine: no ssh to ourselves
else
  bssh() { ssh -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new "$HOST" "$@"; }
fi

if [[ $MODE == --remove ]]; then
  bssh 'sed -i "/omartix-dashboard-\(report\|notify\)$/d" ~/.ssh/authorized_keys && rm -f ~/.local/bin/omartix-dashboard-report'
  say "removed dashboard keys from $HOST"
  exit 0
fi

pub() { pve "pct exec $CTID -- cat /var/lib/omartix-dashboard/ssh/$1_ed25519.pub"; }
report=$(pub report) notify=$(pub notify)
[[ $report == ssh-ed25519* && $notify == ssh-ed25519* ]] || die "no dashboard keys in CT $CTID"

say "installing the report script on $HOST"
bssh 'mkdir -p ~/.local/bin && cat > ~/.local/bin/omartix-dashboard-report.new && chmod 755 ~/.local/bin/omartix-dashboard-report.new && mv ~/.local/bin/omartix-dashboard-report.new ~/.local/bin/omartix-dashboard-report' \
  <"$SRC/box/omartix-dashboard-report"

lines="restrict,from=\"$FROM\",command=\"\$HOME/.local/bin/omartix-dashboard-report\" $report"
if [[ $MODE == notify ]]; then
  bssh 'test -x /usr/bin/omarchy-artix-notify-recv' || die "$HOST has no /usr/bin/omarchy-artix-notify-recv"
  lines+=$'\n'"restrict,from=\"$FROM\",command=\"/usr/bin/omarchy-artix-notify-recv\" $notify"
fi
say "authorizing keys on $HOST"
# replace any earlier dashboard lines; $HOME expands on the box
bssh 'set -e; mkdir -p ~/.ssh; chmod 700 ~/.ssh; touch ~/.ssh/authorized_keys
  sed -i "/omartix-dashboard-\(report\|notify\)$/d" ~/.ssh/authorized_keys
  while IFS= read -r l; do printf "%s\n" "${l//\$HOME/$HOME}" >> ~/.ssh/authorized_keys; done
  chmod 600 ~/.ssh/authorized_keys' <<<"$lines"
say "done: $HOST ($( [[ $MODE == notify ]] && echo 'report + notify' || echo 'report only'))"
