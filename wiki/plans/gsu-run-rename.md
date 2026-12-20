# Plan: rename "sudo window" to "gsu run" (#227)
<!-- Index: Rename sudo window to gsu run (#227) || phase 1 and index note done; phase 2 waits for the user -->

Status: building: phase 2 steps 2-5 left (repo rename, root gsu run, check, symlink removal); phase 1 shipped 2026-12-12 (16c50b2). Phase 2 approved by the user on #227 ("correct mistakes everywhere"); build steps below (2026-12-13).

## What is true today (checked 2026-12-12)
- 54 files mention "sudo-window" or "sudo window" (about 250 hits); 22 use the phrase "sudo window" in prose: 16 in modules/claude, 9 plans, 2 decisions, comms-app, tools/secretary, wiki pages.
- Installed, root-owned: `/usr/local/sbin/claude-sudo-window`, `/usr/local/share/claude-sudo-window/`, `/etc/claude-sudo-window.conf`, logs in `/var/log/claude-sudo-window/`. Other tools read that log path (session facts, watch-gsu-runs, audit post).

## Phase 1: words only (no root, now)
- Prose, help text, app labels, comments, how-tos: "gsu run".
- History stays as written: accepted decision records (never edited), plans and wiki/lessons.md. Plan files keep their names (links stay valid).
- Test: extend modules/claude/gsu-run/tests/test_gsu_wording.sh, which (in CI) fails on "sudo window" in modules, wiki or tools outside an allow-list: history pages, their index lines, and the root-installed scripts left for phase 2.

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

## Phase 2 build steps (2026-12-13; the user: "correct mistakes everywhere", #227)
Recommendation above is overruled by the user: rename everything.

Root paths today (checked 2026-12-13, `ls`, `grep -rl /etc`):
- /usr/local/sbin/claude-sudo-window
- /usr/local/share/claude-sudo-window/ (commands.sh, user-shortcuts.sh)
- /etc/claude-sudo-window.conf
- /etc/systemd/system/claude-sudo-window-cleanup.service (only /etc hit)
- /var/log/claude-sudo-window/ (root:claude 0750, one dir per run)

New names: `gsu-run` everywhere (`claude-gsu-run`, `/var/log/claude-gsu-run/`, ...).

1. Ship A, readers (no root): every reader takes the log/conf/bin path from one helper: new path if present, else old. Test: reader against old-only and new-only trees.
2. Ship B, repo rename (no root): module dir `modules/claude/gsu-run/`, script, test and installer names; CI paths; ship-tests.conf; links in wiki. History (accepted decisions, lessons) stays as written. test_gsu_wording.sh allow-list shrinks to history files.
3. gsu run (the user runs it, one step): new installer installs new names; `mv` log dir; old bin, share dir, conf and log dir become symlinks to the new ones; old unit disabled, new unit enabled; rc links of each user repointed. Undo step reverses it. Snapshot test: list every old+new path before/after.
4. Check: next gsu run logs under the new dir; session facts, watch-gsu-runs, audit post still work.
5. Dated issue (+30 days): remove the symlinks (another small gsu run).

## Phases

Phase 1 is built (16c50b2). Phase 2 steps 3 (root gsu run), 4 (check after it) and 5 (remove symlinks after 30 days) are left out: they need the user's gsu run.

1. Phase 1, words only (built: #227)
2. Phase 2 step 1, readers helper (new path first, else old) with tests on old-only and new-only trees (built: #1094)
3. Phase 2 step 2, repo rename to modules/claude/gsu-run/ (built: #1107). A relative symlink modules/claude/sudo-window -> gsu-run stays until step 5: the user units claude-watch-gsu-runs and claude-sudo-audit-post run scripts from the checkout by the old path, and the CI workflow still names it (a worker cannot push workflow files).
