# Plan: rename "sudo window" to "gsu run" (#227)

Status: draft 2026-12-12. From #187: Claude no longer gets sudo in a time window (decision 0030: gsu runs only), but scripts and docs still say "sudo window".

## What is true today (checked 2026-12-12)
- 54 files in this repo mention it (about 250 hits): 16 in modules/claude, 9 plans, 2 decisions, comms-app, tools/secretary, wiki pages.
- Installed, root-owned: `/usr/local/sbin/claude-sudo-window`, `/usr/local/share/claude-sudo-window/`, `/etc/claude-sudo-window.conf`, logs in `/var/log/claude-sudo-window/`. Other tools read that log path (session facts, watch-gsu-runs, audit post).

## Phase 1: words only (no root, now)
- Prose, help text, app labels, comments, how-tos: "gsu run".
- History stays as written: accepted decision records (never edited), plans and wiki/lessons.md. Plan files keep their names (links stay valid).
- Test: modules/claude/sudo-window/tests/test_gsu_wording.sh (in CI) fails on "sudo window" in modules, wiki or tools outside an allow-list: history pages, their index lines, and the root-installed scripts left for phase 2.

## Phase 2: file and path names (needs one gsu run by the user)
- Module dir, scripts, conf and log dir get `gsu-run` names. The old command and log path stay as symlinks for 30 days, so nothing breaks mid-run; readers look at the new path first.
- Root-owned files: done by a gsu plan the user runs, with a rollback step.

## Recommendation
Phase 1 now. Phase 2 is churn in root-owned files for names only Claude sees; it is worth it only if the old names confuse the user somewhere they look (logs on the phone, commands to type).
