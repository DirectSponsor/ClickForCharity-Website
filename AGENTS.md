# clickforcharity.net — agent guide

Shared rules: `../../AGENTS.md` (house-wide) and `../AGENTS.md` (DirectSponsor network). Read
both first. Anything below takes precedence over them.

## Index

| Section | Use it for |
|---|---|
| **Brief** | What the site is, who it's for |
| **Current** | What is live now, as of 2026-11-29 |
| **Data** | Paths, endpoints, secrets, deploy |
| **Rules** | The things that break the site if you get them wrong |
| **Monitoring** | The checker that lives in a different repo |
| **Archive** | Decisions that no longer apply |

## Brief

Users support real, verified charitable projects through actions instead of money: they complete
tasks and view ads to earn coins, then allocate those coins to a project. Live at
clickforcharity.net. Part of the DirectSponsor network — shared auth, but not shared code.

## Current (2026-11-29)

| Thing | State |
|---|---|
| Server | es1 (`es1-clickforcharity`, 89.116.173.103), Debian 12, PHP/Apache |
| Web root, local | `~/work/projects/clickforcharity.net/site/` |
| Web root, server | `/var/www/clickforcharity.net/public_html/` |
| Live user data | `/var/clickforcharity-data/` — not in the repo, never deployed to |
| Storage | flat files, no database |
| Content | HTML includes expanded by `build.sh` |
| Auth | shared JWT from auth.directsponsor.org |

## Data

| Path | Purpose |
|---|---|
| `site/` | Web root — HTML, PHP, assets |
| `site/api/` | PHP API endpoints |
| `includes/` | Reusable HTML fragments: source for `build.sh`, **not** inside `site/` |
| `docs/` | Documentation (`docs/BALANCE_SECRET.md`) |
| `build.sh` | Expands includes across all pages |
| `deploy.sh` | Commit, push, rsync to es1, fix permissions |
| `add-changelog.sh` | User-facing changelog entry |

### Systems

- **Tasks / PTC** — `api/get-tasks.php`, `api/save-task.php`
- **Banner ads** — rotated by `api/get-ads.php`, managed in `admin-ads.html`
- **Balance** — read via `api/get_balance.php`, written through `site/api/write_balance.php`
- **Includes** — `<!-- include file.html -->` … `<!-- end include file.html -->`, expanded by
  `build.sh`. Edit the fragment in `includes/`, run `build.sh`, never hand-edit the copies.

## Rules

1. **`/var/clickforcharity-data/` is untouchable.** It sits parallel to `site/`, not inside it.
   Never rsync, deploy or commit it.
2. **`write_balance.php` needs the shared secret to match.** It proxies coin awards to the auth
   server; the secret is at `/etc/ds-balance-secret` on **both** es1 and es3 and the two must be
   identical. If it is missing on es1, **every coin award fails silently with `Forbidden`** — no
   error the user sees. Check this first when awards stop working. Detail: `docs/BALANCE_SECRET.md`.
3. **After content changes, run `build.sh`**, or the included blocks on other pages stay stale.
4. **Deploy only with `./deploy.sh`.** It handles permissions, backups and the push; a hand rsync
   gets the ownership wrong.
5. **Significant work gets a changelog entry** — `./add-changelog.sh`, per the convention in
   `../AGENTS.md`.

## Monitoring

**Nothing watches the PTC page any more.** The link checker that lived in `~/work/monitors/`
(Playwright, loaded `ptc.html`, waited for `#task-list a.btn-visit`, HEADed 2 random task links,
Telegram on failure) was removed 2026-11-30 — it had been failing since 2026-04-25 and Andy
dropped it. Site uptime is covered by Uptime Kuma (`uptime.satoshihost.com`), not by PTC-specific
checks. If a task link is dead, a user has to report it. The replacement is planned, not built:
`../../monitors/LINK-CHECKER-PLAN.md` (it deliberately will not click paid task links).

## Archive

- The ecosystem roster, the "user data must never be exposed" rule and the changelog block were
  removed 2026-11-29 — they now live once, in `../AGENTS.md` and `../../AGENTS.md`. Nothing local
  was lost: the paths, secret locations and the changelog script itself are all still here.

*Last updated: 2026-11-29*
