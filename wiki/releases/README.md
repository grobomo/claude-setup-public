# Releases: audit reports

`tools/run-release-audit vX.Y.Z` writes `vX.Y.Z-audit.md` here (#1298, #1293): one row per check, result pass, fail, waived or skip.

- Blockers (exit 1): secrets in the tree or the git history, HIGH or CRITICAL OSV advisories on pinned PyPI dependencies. `--fast` runs only these (hotfix path).
- Other failures (dead links, missing docs, stale files, stale paths) are listed, not blocking.
- Waive an item in `audit-waivers.txt` here: one line `ITEM: reason`.
- Offline: `--no-network` marks links and OSV as skip, never pass.
