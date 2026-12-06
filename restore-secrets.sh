#!/bin/bash
# Put secrets from an omartix-secrets-*.tar.gpg bundle (made by
# omartix-secrets-backup, see secrets.md) back where they belong.
#   restore-secrets.sh BUNDLE workstation     signing key + ssh key on this machine,
#                                             notify key authorized for autopin
#   restore-secrets.sh BUNDLE autopin [CTID]  keys, autopin.conf, claude.token into CT 116
# Never overwrites a different existing file; plaintext lives only in /dev/shm.
BUNDLE=${1:?bundle}; WHAT=${2:?workstation|autopin}
HERE=$(cd "$(dirname "$0")" && pwd)

stage=$(mktemp -d /dev/shm/omartix-restore.XXXXXX); chmod 700 "$stage"
trap 'rm -rf "$stage"' EXIT
gpg -q --pinentry-mode loopback -d "$BUNDLE" | tar -C "$stage" -x
S=$stage/omartix-secrets
[[ -f $S/README.txt ]] || { echo "not an omartix secrets bundle" >&2; exit 1; }

# site/ first: lib/common.sh needs it
if [[ ! -d $HERE/site && -d $S/site ]]; then
  cp -a "$S/site" "$HERE/site"; echo "  restored: $HERE/site"
fi
source "$HERE/lib/common.sh"

place() {  # place SRC DEST MODE
  local src=$1 dest=$2 mode=$3
  if [[ -e $dest ]]; then
    cmp -s "$src" "$dest" && { echo "  same: $dest"; return; }
    die "$dest exists and differs; move it away first"
  fi
  install -D -m "$mode" "$src" "$dest"; echo "  restored: $dest"
}

case $WHAT in
workstation)
  say "workstation secrets"
  place "$S/workstation/signing-key.secret.asc" "$HOME/.local/share/omarchy-artix-pkgs/signing-key.secret.asc" 600
  place "$S/workstation/pve_root-id_ed25519" "$HOME/.ssh/id_ed25519" 600
  place "$S/workstation/pve_root-id_ed25519.pub" "$HOME/.ssh/id_ed25519.pub" 644
  [[ -e $HOME/.ssh/pve_root ]] || ln -s id_ed25519 "$HOME/.ssh/pve_root"
  gpg -q --import "$S/workstation/signing-key.secret.asc" && echo "  imported signing key into gpg"
  # autopin's notifications arrive over ssh with this key, pinned to notify-recv
  line="restrict,command=\"/usr/bin/omarchy-artix-notify-recv\" $(cat "$S/ct116-autopin/.ssh/omarchy-artix-notify.pub")"
  grep -qF "$(cut -d' ' -f2 "$S/ct116-autopin/.ssh/omarchy-artix-notify.pub")" "$HOME/.ssh/authorized_keys" 2>/dev/null \
    || { echo "$line" >>"$HOME/.ssh/authorized_keys"; chmod 600 "$HOME/.ssh/authorized_keys"; echo "  authorized autopin notify key"; }
  echo "Other boxes that get notifications (NUC, uConsole) need the same authorized_keys line:"
  echo "  $line"
  ;;
autopin)
  CTID=${3:-$AUTOPIN_CTID}
  say "autopin secrets into CT $CTID"
  for f in omarchy-artix-autopin omarchy-artix-notify omarchy-artix-pkgs-bump; do
    ct_put "$CTID" "/home/autopin/.ssh/$f" 600 autopin:autopin <"$S/ct116-autopin/.ssh/$f"
    ct_put "$CTID" "/home/autopin/.ssh/$f.pub" 644 autopin:autopin <"$S/ct116-autopin/.ssh/$f.pub"
  done
  ct_run "$CTID" <<<'install -d -o autopin -g autopin -m 755 /home/autopin/.config /home/autopin/.config/omarchy-artix'
  ct_put "$CTID" /home/autopin/.config/omarchy-artix/autopin.conf 644 autopin:autopin <"$S/ct116-autopin/.config/omarchy-artix/autopin.conf"
  ct_put "$CTID" /home/autopin/.config/omarchy-artix/claude.token 600 autopin:autopin <"$S/ct116-autopin/.config/omarchy-artix/claude.token"
  echo "  done"
  ;;
*) die "unknown target $WHAT" ;;
esac
