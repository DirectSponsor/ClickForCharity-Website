# clickforcharity.net - to do

- [ ] Fix `deploy.sh` backup before another full-site deploy: the local tar excludes `site/`
  and cannot restore overwritten webroot files. Make an off-webroot copy of the actual
  server webroot before rsync, verify it is usable, and document a restore procedure.
- [ ] Make `preview_deletions()` fail on an rsync error instead of hiding stderr and
  reporting "No files will be deleted". Review the **full** dry-run, not just deletions,
  before accepting any `--delete`; never use `--auto` to approve unreviewed deletions.

*Last updated: 2026-12-08*
