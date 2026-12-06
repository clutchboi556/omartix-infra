#!/bin/bash
# Rebuild the omarchy-artix autopin container (CT 116) on pve2.
#   ct/autopin/create.sh SECRETS_BUNDLE [CTID]
# Uses the newest artix-dinit-autopin template on pve2; if there is none,
# builds one here first (needs an Artix/Arch host with pacman and unshare).
# A CTID other than the inventory one builds a test copy: give it a
# different autopin.conf or stop its cron, or two autopins race on main.
source "$(dirname "$0")/../../lib/common.sh"
HERE=$(cd "$(dirname "$0")" && pwd)
BUNDLE=${1:?usage: create.sh SECRETS_BUNDLE [CTID]}
CTID=${2:-$AUTOPIN_CTID}
[[ -f $BUNDLE ]] || die "no bundle $BUNDLE"
ct_exists "$CTID" && die "CT $CTID already exists; destroy it first or pass another id"

# ---- template --------------------------------------------------------------
name=$(pve "ls /var/lib/vz/template/cache/ | grep -E '^artix-dinit-autopin_.*_amd64\.tar\.zst$' | sort -V | tail -1" || true)
if [[ -z $name ]]; then
  command -v pacman >/dev/null || die "no autopin template on pve2, and building one needs pacman"
  export AUTOPIN_BUILD=${AUTOPIN_BUILD:-$HOME/autopin-build}
  name=artix-dinit-autopin_$(date +%Y%m%d)_amd64.tar.zst
  say "building template $name in $AUTOPIN_BUILD (rootless)"
  [[ ! -e $AUTOPIN_BUILD/root ]] || die "$AUTOPIN_BUILD/root exists; remove it (it is owned by subuids: use unshare --map-auto --map-root-user rm -rf)"
  mkdir -p "$AUTOPIN_BUILD"; cp "$AUTHORIZED_KEYS_FILE" "$AUTOPIN_BUILD/keys"
  unshare --map-auto --map-root-user --mount --pid --fork bash "$HERE/template/build-rootfs.sh"
  TEMPLATE_NAME=$name unshare --map-auto --map-root-user --mount --pid --fork bash "$HERE/template/config-rootfs.sh"
  say "uploading template"
  pve "cat > /var/lib/vz/template/cache/$name" <"$AUTOPIN_BUILD/$name"
fi

# ---- container -------------------------------------------------------------
say "creating CT $CTID from $name"
pve "pct create $CTID local:vztmpl/$name --ostype unmanaged \
  --hostname autopin --cores 2 --memory 2048 --swap 512 \
  --rootfs $PVE_STORAGE:16 \
  --net0 $(net0_for "$CTID" "$AUTOPIN_CTID" "$AUTOPIN_MAC") \
  --unprivileged 1 --features nesting=1 --onboot 1 \
  --description 'omarchy-artix autopin + Claude rebase. Artix dinit. Built by omartix-infra.'"
pve "pct start $CTID"
say "neutralizing hardware-only dinit services, then reboot"
ct_put "$CTID" /root/lxc-overrides.sh 755 root:root <"$HERE/template/lxc-overrides.sh"
ct_run "$CTID" <<<'sh /root/lxc-overrides.sh && rm /root/lxc-overrides.sh'
pve "pct reboot $CTID"
ct_run "$CTID" <<'EOF'
for i in $(seq 60); do getent hosts github.com >/dev/null && exit 0; sleep 2; done
echo "no network after 2 min" >&2; exit 1
EOF

say "system update"
ct_run "$CTID" <<<'pacman -Sy --noconfirm --needed artix-keyring archlinux-keyring && pacman -Su --noconfirm'

"$INFRA/restore-secrets.sh" "$BUNDLE" autopin "$CTID"

say "autopin user: claude, known_hosts, clones, crontab"
# GitHub's host keys from its HTTPS API rather than trust-on-first-use.
gh_keys=$(curl -fsSL https://api.github.com/meta | python3 -c 'import json,sys; [print("github.com", k) for k in json.load(sys.stdin)["ssh_keys"]]')
ct_put "$CTID" /home/autopin/.ssh/known_hosts 644 autopin:autopin <<<"$gh_keys"
ct_put "$CTID" /home/autopin/.crontab.omartix 644 autopin:autopin <"$HERE/crontab"
ct_run "$CTID" "$GITHUB_OWNER" <<'EOF'
set -euo pipefail
owner=$1
su - autopin -s /bin/bash -c "
set -euo pipefail
git config --global user.name $owner
git config --global user.email 116775587+$owner@users.noreply.github.com
echo prefix=\$HOME/.local > ~/.npmrc
grep -q 'HOME/.local/bin' ~/.bashrc || echo 'export PATH=\$HOME/.local/bin:\$PATH' >> ~/.bashrc
npm install -g --silent @anthropic-ai/claude-code
clone() {  # clone over ssh with the repo's deploy key, leave origin on https like the live box
  [[ -d ~/\$1 ]] && return
  GIT_SSH_COMMAND=\"ssh -i ~/.ssh/\$2 -o IdentitiesOnly=yes -o BatchMode=yes\" git clone -q git@github.com:$owner/\$1.git ~/\$1
  git -C ~/\$1 remote set-url origin https://github.com/$owner/\$1.git
}
clone omarchy-artix omarchy-artix-autopin
clone omarchy-artix-pkgs omarchy-artix-pkgs-bump
crontab ~/.crontab.omartix && rm ~/.crontab.omartix
"
EOF

cat <<EOF
CT $CTID ready. Check:
  ssh $PVE_HOST "pct exec $CTID -- su - autopin -c 'omarchy-artix/bin/omarchy-artix-claude-check'"
  ssh $PVE_HOST "pct exec $CTID -- su - autopin -c 'omarchy-artix/bin/omarchy-artix-autopin --dry-run'"
EOF
