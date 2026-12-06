#!/bin/bash
# Bundle omartix infrastructure secrets into one passphrase-encrypted file.
# Plaintext only ever sits in a private tmpfs dir that is wiped on exit.
# Restore: gpg -d omartix-secrets-DATE.tar.gpg | tar -x
source "$(dirname "$(readlink -f "$0")")/lib/common.sh"

out=${1:-$HOME/omartix-secrets-$(date +%Y%m%d).tar.gpg}

stage=$(mktemp -d /dev/shm/omartix-secrets.XXXXXX)
chmod 700 "$stage"
trap 'rm -rf "$stage"' EXIT
b=$stage/omartix-secrets
mkdir -p "$b/workstation" "$b/ct116-autopin"
cp -a "$INFRA/site" "$b/site"

cp -a "$HOME/.local/share/omarchy-artix-pkgs/signing-key.secret.asc" "$b/workstation/"
cp -aL "$HOME/.ssh/id_ed25519" "$b/workstation/pve_root-id_ed25519"
cp -a "$HOME/.ssh/id_ed25519.pub" "$b/workstation/pve_root-id_ed25519.pub"

echo "Fetching autopin secrets from CT $AUTOPIN_CTID..."
pve "pct exec $AUTOPIN_CTID -- tar -C /home/autopin -c .ssh/omarchy-artix-autopin .ssh/omarchy-artix-autopin.pub .ssh/omarchy-artix-notify .ssh/omarchy-artix-notify.pub .ssh/omarchy-artix-pkgs-bump .ssh/omarchy-artix-pkgs-bump.pub .config/omarchy-artix/autopin.conf .config/omarchy-artix/claude.token" \
  | tar -C "$b/ct116-autopin" -x

cat > "$b/README.txt" <<EOF
omartix secrets bundle, made $(date -Is) on $(hostname)

workstation/signing-key.secret.asc
    Package signing key C2462E8089B725931A1EC502A583C277941807AB
    (omartix repos; also GitHub secret PKG_SIGNING_KEY in omarchy-artix-pkgs).
    Restore: gpg --import; re-set the GitHub secret if needed.
workstation/pve_root-id_ed25519(.pub)
    Workstation SSH key (~/.ssh/id_ed25519, symlinked as ~/.ssh/pve_root):
    root on pve2 and the other boxes.
ct116-autopin/.ssh/*
    autopin user keys in CT 116: omarchy-artix-autopin (push to omarchy-artix),
    omarchy-artix-notify, omarchy-artix-pkgs-bump (deploy key, write, omarchy-artix-pkgs).
ct116-autopin/.config/omarchy-artix/{autopin.conf,claude.token}
    autopin config and the Claude token it uses for rebases.
site/
    omartix-infra site config (inventory.env, authorized_keys); goes back into
    the omartix-infra checkout.

NOT included (regenerate instead): GitHub token OMARCHY_ARTIX_TOKEN (read-only,
pkgs CI secret), Cloudflare/R2 credentials.
EOF

echo "Choose a passphrase. Store it in your head/password manager, NOT next to this file."
tar -C "$stage" -c omartix-secrets \
  | gpg --symmetric --cipher-algo AES256 --pinentry-mode loopback -o "$out"
chmod 600 "$out"

echo "Verifying (enter the passphrase again)..."
gpg -q --pinentry-mode loopback -d "$out" | tar -t
echo "OK: $out"
