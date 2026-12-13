# Plan: rename "sudo window" to "gsu run" (#227)

Status: phase 1 shipped 2026-12-12 (16c50b2); index note added (#227 PR); phase 2 waits for the user. From #187: Claude no longer gets sudo in a time window (decision 0030: gsu runs only), but scripts and docs still say "sudo window".

## What is true today (checked 2026-12-12)
- 54 files mention "sudo-window" or "sudo window" (about 250 hits); 22 use the phrase "sudo window" in prose: 16 in modules/claude, 9 plans, 2 decisions, comms-app, tools/secretary, wiki pages.
- Installed, root-owned: `/usr/local/sbin/claude-sudo-window`, `/usr/local/share/claude-sudo-window/`, `/etc/claude-sudo-window.conf`, logs in `/var/log/claude-sudo-window/`. Other tools read that log path (session facts, watch-gsu-runs, audit post).

## Phase 1: words only (no root, now)
- Prose, help text, app labels, comments, how-tos: "gsu run".
- History stays as written: accepted decision records (never edited), plans and wiki/lessons.md. Plan files keep their names (links stay valid).
- Test: extend modules/claude/sudo-window/tests/test_gsu_wording.sh, which (in CI) fails on "sudo window" in modules, wiki or tools outside an allow-list: history pages, their index lines, and the root-installed scripts left for phase 2.

## Phase 2: file and path names (needs one gsu run by the user)
- Module dir, scripts, conf and log dir get `gsu-run` names. The old command and log path stay as symlinks for 30 days, so nothing breaks mid-run; readers look at the new path first.
- Root-owned files: done by a gsu plan the user runs, with a rollback step.

## Phase 2 details (fresh review 2026-12-12; the user asked for it on #227)
- Renamed too: the module folder, /usr/local/share/claude-sudo-window/ and the cleanup.service unit.
- Readers move first, in an earlier ship: show-session-facts, block-sudo-probes, watch-gsu-runs and post-sudo-audits read the new path, then the old one.
- Old paths stay as symlinks for 30 days; a dated issue owns removing them.
- A maintenance script does the root part; a snapshot test lists every path before and after; check sudoers for the old names.
- Rollback: the script's undo step; a test runs a reader against the old path only.

## Recommendation
Phase 1 now. Phase 2 is churn in root-owned files for names only Claude sees; it is worth it only if the old names confuse the user somewhere they look (logs on the phone, commands to type).
