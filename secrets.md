# Secrets

Nothing in this repo is secret. Everything below lives in one encrypted
bundle, made by `backup-secrets.sh` (`omartix-secrets-backup` on the
workstation) and put back by `restore-secrets.sh`.

**Bundle:** `omartix-secrets-YYYYMMDD.tar.gpg`, gpg symmetric AES-256.
Copies: USB stick, Google Drive. The passphrase is NOT stored with it.
Re-run the backup after rotating anything in the table.

| Secret | Lives on | Used for | If lost |
|---|---|---|---|
| Package signing key `C2462E80…941807AB` | workstation `~/.local/share/omarchy-artix-pkgs/signing-key.secret.asc`; GitHub secret `PKG_SIGNING_KEY` (omarchy-artix-pkgs) | signs omartix packages + dbs | **every box must trust a new key**; avoid |
| Workstation SSH key (`~/.ssh/id_ed25519`, `pve_root` symlink) | workstation | root on pve2, boxes | new key, re-authorize everywhere |
| `omarchy-artix-autopin` | CT 116 `~autopin/.ssh` | deploy key, write, omarchy-artix | new deploy key on GitHub |
| `omarchy-artix-pkgs-bump` | CT 116 `~autopin/.ssh` | deploy key, write, omarchy-artix-pkgs | new deploy key on GitHub |
| `omarchy-artix-notify` | CT 116 `~autopin/.ssh`; pubkey in boxes' `authorized_keys` pinned to `omarchy-artix-notify-recv` | desktop notifications from autopin | new key, re-authorize on boxes |
| `autopin.conf` | CT 116 `~autopin/.config/omarchy-artix` | autopin settings (not secret, kept for convenience) | rewrite |
| `site/` (inventory.env, authorized_keys) | workstation `omartix-infra/site/` (git-ignored) | hosts, CT ids, MACs, container ssh keys | rewrite from inventory.env.example |
| `dashboard-password` | workstation `site/` (in the bundle); hashed in CT 120 `/var/lib/omartix-dashboard/auth` | basic auth on the dashboard | `deploy.sh` makes a new one if the file is gone and the CT has none |
| `claude.token` | CT 116 `~autopin/.config/omarchy-artix` | Claude rebases/autofix | `claude setup-token` again |

**Not in the bundle (regenerate instead):**
- `OMARCHY_ARTIX_TOKEN`: read-only GitHub token, secret in omarchy-artix-pkgs CI.
- Cloudflare R2 token for the `omartix-mirror` bucket (to become a GitHub
  Actions secret; until then `~/.config/omartix-r2.env` on the workstation).
- Dashboard ssh keys (CT 120, made by create.sh; re-run `box/dashboard-authorize.sh`)
  and its fine-grained GitHub token (Actions: write on omarchy-artix-pkgs +
  omartix-mirror; `/var/lib/omartix-dashboard/github-token`).
- Tailscale node keys: re-join with `tailscale up`.
