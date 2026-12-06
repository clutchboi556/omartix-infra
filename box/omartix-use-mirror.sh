#!/bin/bash
# Point a box's Artix/Armtix repos at mirror.omartix.org ONLY.
#   sudo bash omartix-use-mirror.sh          switch (re-run safe)
#   sudo bash omartix-use-mirror.sh undo     restore the backup from the first switch
#
# Only, not first: pacman takes each database from the first server that
# answers, and the database decides what gets installed. With the stock mirrors
# as fallbacks, an outage of mirror.omartix.org would quietly hand pacman the
# ungated upstream database. Without them, updates just fail until it is back.
# (Packages are checked against the database's hashes, so where they come from
# matters less; but they come from here too.)
#
# aarch64 (Armtix, unsigned): also writes /etc/omarchy-artix/mirror-vouch.conf,
# so omarchy-artix-syu and the pacman guard accept the gated databases only
# once the checker on pve2 (CT 117) has confirmed them. Needs omarchy-artix with
# omarchy-artix-vouch installed first, or every update would be refused.
set -euo pipefail
CONF=${PACMAN_CONF:-/etc/pacman.conf}
LIST=${OMARTIX_LIST:-/etc/pacman.d/omartix-mirrorlist}
VOUCH=${OMARTIX_VOUCH:-/etc/omarchy-artix/mirror-vouch.conf}
CHECKERS=${OMARTIX_CHECKERS:-"http://100.88.203.63/r2-check.json http://192.168.50.162/r2-check.json"}
BAK=$CONF.bak-omartix-mirror
ARCH=$(uname -m)

if [[ ${1:-} == undo ]]; then
  [[ -f $BAK ]] || { echo "no backup $BAK"; exit 1; }
  cp -a "$BAK" "$CONF"; rm -f "$LIST" "$VOUCH"; echo "restored $CONF from $BAK"; exit 0
fi

if [[ $ARCH == aarch64 ]] && ! command -v omarchy-artix-vouch >/dev/null; then
  echo "omarchy-artix-vouch is not installed yet: update omarchy-artix first"; exit 1
fi

[[ -f $BAK ]] || cp -a "$CONF" "$BAK"
printf '%s\n' '# omartix gated mirror (github.com/clutchboi556/omartix-mirror)' \
  'Server = https://mirror.omartix.org/artix/$repo/os/$arch' >"$LIST"
if [[ $ARCH == aarch64 ]]; then
  install -d -m755 "$(dirname "$VOUCH")"
  printf '%s\n' '# omarchy-artix-vouch: gated mirror prefix, then the checkers (pve2 CT 117: tailnet, LAN)' \
    "https://mirror.omartix.org/  $CHECKERS" >"$VOUCH"
fi

# In the Artix/Armtix repo sections: drop every Server/Include line, put ours in
# their place. Other sections (omartix-testing, omarchy, ...) are untouched.
tmp=$(mktemp)
awk -v list="$LIST" '
  /^\[/ { sec = $0; ours = (sec ~ /^\[(system|world|galaxy|lib32|armtix)\]$/); done = 0 }
  ours && /^(Include|Server) *=/ { if (!done) { print "Include = " list; done = 1 }; next }
  { print }' "$CONF" >"$tmp"
if cmp -s "$tmp" "$CONF"; then echo "already switched"; rm -f "$tmp"
else cat "$tmp" >"$CONF"; rm -f "$tmp"; echo "switched; backup at $BAK"; fi
grep -nB2 "Include = $LIST" "$CONF"
