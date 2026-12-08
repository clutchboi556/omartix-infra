# omartix-infra

Everything needed to rebuild omartix's infrastructure from nothing but this
repo, the omarchy-artix checkout and the encrypted secrets bundle
([secrets.md](secrets.md)).

| What | Where | Rebuild |
|---|---|---|
| autopin: follows upstream Omarchy, pins/rebases the patch series, bumps recipes | CT 116 on pve2 (Artix dinit) | `ct/autopin/create.sh BUNDLE` |
| Armtix aarch64 mirror: publishes only dbs the Armtix mirrors agree on | CT 117 on pve2 (Debian 13), tailnet `armtix-mirror` | `ct/armtix-mirror/create.sh` |
| omartix dashboard: version matrix, mirror, CI, boxes; alerts + workflow buttons | CT 120 on pve2 (Debian 13), LAN only + basic auth | `ct/dashboard/create.sh`, `ct/dashboard/deploy.sh`, `box/dashboard-authorize.sh` per box |
| Package builds + signed repos | GitHub Actions in `omarchy-artix-pkgs` | in that repo |
| Domain `omartix.org`, R2 bucket `omartix-mirror` | Cloudflare | manual (dashboard) |

Hosts, IDs and the ssh keys allowed into containers live in `site/` (git-ignored;
template: [inventory.env.example](inventory.env.example)). `site/` travels in
the secrets bundle, so a restore brings it back. Scripts run from the
workstation and drive pve2 over ssh (`pct`).

## Disaster recovery order

1. New workstation: install Artix, clone this repo and `omarchy-artix`, then
   `./restore-secrets.sh omartix-secrets-*.tar.gpg workstation` (also restores `site/`).
2. pve2 back up (Proxmox install is manual).
3. `ct/autopin/create.sh omartix-secrets-*.tar.gpg`
4. `ct/armtix-mirror/create.sh`, then its printed manual steps (Tailscale, first sync).
5. `ct/dashboard/create.sh && ct/dashboard/deploy.sh`, then
   `box/dashboard-authorize.sh 120 USER@HOST [notify]` for each box (new keys
   each rebuild), and the GitHub token (omartix-dashboard README).

Both create scripts refuse to touch an existing container. Passing another
CTID builds a test copy (with a Proxmox-assigned MAC) next to the live one.

## Armtix mirror: trust after a rebuild

The mirror's history (`state.sqlite`: accepted hashes, agreed dbs) is lost
with the container. A fresh mirror publishes a repo as verified only when at
least two Armtix mirrors serve the identical db. If only one is up, attest a
db hash you have checked some other way:

    omarchy-artix-mirror --attest REPO SHA256 "how you checked it"

## Not covered yet

- The x86_64 Artix snapshot mirror (planned: GitHub Actions to R2).
- Proxmox host config itself, router DHCP reservations.
