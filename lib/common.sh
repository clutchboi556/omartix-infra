# Shared helpers for omartix-infra scripts. Source, don't run.
set -euo pipefail
INFRA=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
[[ -f $INFRA/site/inventory.env ]] || { echo "missing site/inventory.env: copy inventory.env.example, or restore it from the secrets bundle" >&2; exit 1; }
# shellcheck source=../site/inventory.env
source "$INFRA/site/inventory.env"

say() { printf '\e[1m==> %s\e[0m\n' "$*"; }
warn() { printf '\e[33mwarning:\e[0m %s\n' "$*" >&2; }
die() { printf '\e[31merror:\e[0m %s\n' "$*" >&2; exit 1; }

# Run a command string on the Proxmox host.
pve() { ssh -o ConnectTimeout=10 -o BatchMode=yes -i "$PVE_KEY" "$PVE_HOST" "$@"; }

ct_exists() { pve "pct status $1" >/dev/null 2>&1; }

# Run a bash script (read from stdin) inside a container: ct_run ID [args...]
ct_run() { local id=$1; shift; pve "pct exec $id -- bash -s -- $(printf '%q ' "$@")"; }

# Write stdin to a file inside a container: ct_put ID DEST MODE OWNER[:GROUP]
ct_put() {
  local id=$1 dest=$2 mode=$3 owner=$4
  pve "pct exec $id -- sh -c 'umask 077; cat > $(printf %q "$dest").new && chown $owner $(printf %q "$dest").new && chmod $mode $(printf %q "$dest").new && mv $(printf %q "$dest").new $(printf %q "$dest")'"
}

# Newest template matching a pattern, downloaded to 'local' if missing.
# Prints the volid (local:vztmpl/NAME).
pve_template() {
  local pat=$1 name
  name=$(pve "ls /var/lib/vz/template/cache/ | grep -E '$pat' | sort -V | tail -1" || true)
  if [[ -z $name ]]; then
    pve "pveam update >/dev/null"
    name=$(pve "pveam available --section system | awk '{print \$2}' | grep -E '$pat' | sort -V | tail -1")
    [[ -n $name ]] || die "no template matching $pat"
    say "downloading template $name" >&2
    pve "pveam download local $name >/dev/null"
  fi
  echo "local:vztmpl/$name"
}

# --net0 value: keep the inventory MAC only for the inventory CT id, so a test
# container built under another id never fights the live one for its lease.
net0_for() {
  local id=$1 want=$2 mac=$3 n="name=eth0,bridge=$PVE_BRIDGE,firewall=1,ip=dhcp,type=veth"
  [[ $id == "$want" ]] && n+=",hwaddr=$mac"
  echo "$n"
}
