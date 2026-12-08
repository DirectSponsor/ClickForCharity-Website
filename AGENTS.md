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
| **Deploy safety** | Verified paths, rollback backups, and safe deploy checks |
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
| `deploy.sh` | Commit/push, preview, back up webroot, rsync to es1, verify, offer archive cleanup |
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
4. **Deploy only with `./deploy.sh` after reviewing the full dry run** (Deploy safety below).
   Do not hand rsync: the script sets the required ownership and permissions.
5. **Significant work gets a changelog entry** — `./add-changelog.sh`, per the convention in
   `../AGENTS.md`.

## Deploy safety (read-only site check 2026-12-08)

- `deploy.sh` rsyncs **all** of `site/` to `/var/www/clickforcharity.net/public_html/` on
  `clickforcharity` with `--delete`, then recursively sets ownership to `www-data` and modes to
  755 (dirs) / 644 (files). `/var/clickforcharity-data/` is outside that destination.
- The only server-only path found inside the webroot is `data/analytics/` (266 JSON reports,
  ~1.1 MB); the script excludes it. No webroot symlinks were found. The exact-option rsync
  dry run exited 0 with **zero deletions**; a checksum dry run found only `thank-you/index.html`
  and `thank-you/ReadMe.txt` changed, plus four new font/licence files and their directory.
- **Rollback backup:** before rsync, `deploy.sh` snapshots the actual live webroot to
  `/root/backups/clickforcharity-deploys/` on es1. It checks archive readability and
  required files; the archive includes `data/analytics/`, stays outside the webroot,
  and is restricted to root (directory 700, file 600). `/var/clickforcharity-data/`
  is outside the backup and deploy paths; the separate daily server backups cover it.
  The old local tar under `~/backups/clickforcharity-deploys/` duplicated git-tracked
  source and is no longer created. Seven legacy local archives were removed with Andy's
  explicit approval on 2026-12-08; the server snapshot was left intact.
- **Retention:** after successful HTTP checks of `/`, `/thank-you/` and both fonts,
  keep the two newest verified server snapshots. `deploy.sh` lists exact older
  archive paths and asks separately before removing them; `--auto` leaves them
  untouched. A failed deploy or site check never prunes a snapshot.
- The dry run now prints all changes, fails on rsync errors, and refuses to auto-approve
  deletions. Before any deploy inspect `git status`, the full preview and the backup path;
  confirm `data/analytics/` remains excluded from the rsync. The deploy script can still
  auto-commit dirty worktrees, so do not run it with unrelated changes.
- **Gotcha (2026-12-08):** rsync says `cannot delete non-empty directory: data` because
  only the excluded server-side `data/analytics/` exists there. The deploy returned 0;
  all 266 reports remained. Check the exit code and report count; do not treat the
  message alone as a deletion or silently remove the exclusion.
- **Recovery (requires explicit approval; do not run a restore during an audit):** verify
  the latest remote archive with `tar -tzf`, then extract the needed site files into
  `/var/www/clickforcharity.net/` from its `public_html/` tree. Do not overwrite newer
  `public_html/data/analytics/` reports in a site-code rollback; inspect any new paths
  separately because tar extraction does not delete files added by a failed deploy.
  Git has the deploy source, not the previous live site; use the remote snapshot.
- After deployment, also confirm in a browser that the thank-you page makes no
  Google Fonts requests and its countdown reaches the smiley.

The 2026-12-08 deploy had zero deletions and created/verified local and server archives
before copying the thank-you fonts. The server archive was mode 600 under `/root/backups/`;
the live page and both fonts returned 200, loaded on desktop/mobile, and the timer reached
its smiley without a Google Fonts request. No restore was run.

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

*Last updated: 2026-12-08*
