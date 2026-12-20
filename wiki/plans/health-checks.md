# Plan: health checks from one manifest (#166)
<!-- Index: Health checks from one manifest, staggered (#166) -->

Status: built (#1037, 2026-12-17): `app-pages` on, every 6 h, TIMEOUT=90 (one real run: 29 s, one small Haiku call). Unit-file drift alert on (`unit-drift`). Built: manifest runner, stagger, timeouts, auto-fix + RCA, restart-app, run-timer-job, status-now, timers-overdue, --list.

Ask (user, #166): "plan it". Then: "Run it every minute, but schedule most tasks every 5 min. Stagger them to avoid overwhelming server".

Related: [qa-watch.md](qa-watch.md) (Verify watch), [schedule-view.md](schedule-view.md) (#193, list of all timers), [heartbeat.md](heartbeat.md), [self-management.md](self-management.md). This plan adds the checks; schedule-view stays the place to see the timers.

## Facts (checked 2026-12-11)
- 16 user timers today (`systemctl --user list-timers --all`), each with its own unit and log. Their failures show only in `systemctl --user --failed`, which nobody reads unless asked.
- schedule-view.md chose one timer per job (no master timers). This plan does not change the existing jobs; it adds one runner for small checks only.

## Design
1. Manifest `modules/monitoring/health-checks/checks.conf`, one line per check:
   ```
   name  every  on-fail  command
   disk  5m     post     check-disk 90
   ```
   `every` is 1m, 5m, 15m, 1h or 3h. `on-fail` is `post` (goes to the Health issue) or `log` (journal only).
2. One user timer, `run-health-checks.timer`, fires every minute (`OnCalendar=*:*:00`, `AccuracySec=1s`).
3. Stagger: a check runs when `minute mod interval == hash(name) mod interval`. So the 5 min checks spread over the 5 minutes instead of all firing at :00, :05. The hash is fixed per name, so a check always runs on the same minute (easy to predict, shown in `--list`).
4. Each check gets a timeout (default 20 s) and runs at low priority (`Nice=10`, `IOSchedulingClass=idle` on the service). One slow check cannot block the next minute: a lock skips the run if the last one is still going, and says so in the journal.
5. Results go to `~/.local/state/claude-setup/health.tsv` (name, last run, ok/fail, short text). A failure posts only when it changes state (ok -> fail, fail -> ok), so a broken disk check does not post every 5 minutes.
6. All posts go to one pinned "Health" issue as comments. No new card per failure.
7. First checks (plain scripts, no AI):
   - every 5m: free memory, disk use, load, `systemctl --user --failed`, todo app answers on its port, secretary queue not stuck.
   - every 15m: each listed timer ran within 2x its period (from the JSON of `list-timers`).
   - every 1h: WireGuard up (no root: reads the snapshot file the VPN alert writes).
8. AI checks (Haiku) only for judgment, and rarely: the status line vs the board (#166 original bug) every 3h. Cost is shown in the usage report.
9. `run-health-checks --list` prints each check with its interval and minute; schedule-view (#193) shows it as one row.

## Tests
Fake clock and fake checks: the stagger puts 5m checks on their hash minute only; a hung check is killed at the timeout; a failure posts once, again only on recovery; the lock skips an overlapping run; a bad manifest line is reported and skipped (others still run). Mutants: drop the stagger, post every failure, drop the timeout.

## Install
User timer only, no root, no new packages. Logged in the server changelog.

## Undo
`systemctl --user disable --now run-health-checks.timer`; delete the module.

## Auto-fix (#224: "auto fix without my intervention asap ... just to rebuild what we already built do it yourself")
Scope: put back what is already built. No sudo, no security changes, no edits to the repo tree.

Research (rule 7): systemd's `Restart=` plus start limits is the usual first layer, and `OnFailure=` or an outside checker handles what is left ([Red Hat: systemd automate recovery](https://www.redhat.com/sysadmin/systemd-automate-recovery)). Running a second restarter (monit) next to `Restart=` makes the two fight. One r/linuxadmin thread asks exactly this ("Monit together with Systemd"), but its comments were not visible. Choice: systemd stays the only supervisor, and the runner acts only after systemd has given up. No monit: it would add a package and a second supervisor.

Reviewed by a fresh subagent on 2026-12-12. All 9 findings are folded in below.

### Phase 1 (ship asap)
1. Manifest: a 5th column, `fix`. It is `-` for none, or `restart-unit:UNIT`. Fixes are named actions in the runner, never free shell from the manifest.
2. `restart-unit` acts only when every guard passes:
   - The unit is listed in checks.conf and its unit file comes from `modules/` (allowlist).
   - The unit does not match `sudo-window|agent-firewall|hardening|lock`, and is not the runner or the Claude session unit (hard deny).
   - `ActiveState=failed`. Never act while it is `activating` or waiting for systemd's own auto-restart.
   - The module's tree is clean: `git status --porcelain modules/<mod>` is empty. Otherwise Claude may be mid-edit, so the runner alerts instead of fixing.
   - No ship is running. This uses `ship_running()` imported from keep-working-on-stop.py, in strict mode: if /proc cannot be read, skip the fix.
   - Fewer than 3 fixes for this check in the last 24 h. After that, post "auto-fix paused for X" and only alert.
   - The state file (health.tsv) is written atomically (tmp + rename) before acting. If the write fails, do not fix: otherwise the cap would silently reset.
3. Action: `systemctl --user reset-failed U`, then `start U`, wait 30 s, check again.
   - Fixed: post one line, "fixed: X by restart". The state stays ok.
   - Not fixed: post the failure and queue a secretary wake, so Claude takes over.
4. Posting: if GitHub is down, still queue the wake (the queue is local). Keep the post for a retry next minute, and do not mark it sent.
5. Who watches the runner: send-heartbeat.sh adds `health-last-run`. check-heartbeat.py (it runs off-server on GitHub) opens a `health-down` issue when the value is older than 10 min.
6. Every fix is logged to the journal and posted to the Health issue with the `[claude]` mark.

### RCA after every fix (#224, user: "require an RCA to be written after each fix")
- Each auto-fix (fixed or not) queues a secretary item, "write RCA for auto-fix X". I write `wiki/rca/NNNN-*.md` using the template in wiki/rca/README.md, and the Health post links to it.
- Enforcement: a check `rca-missing` (every 1h) fails when an auto-fix older than 24 h has no RCA page naming it. Each fix gets an id in health.tsv, and the RCA page carries a line `Auto-fix: ID`.
- Clean module tree guard (step 2): built in #533 (`tree_dirty()` in the runner, called in `repair()`, so it guards restart-unit and restart-app alike).
- Phase 1 (with restart-unit). Built in #523: id `CHECK-YYYYMMDD-HHMM` per auto-fix run in health.json (`fix_ids`, not health.tsv), item via `tools/secretary add-local alert`, check `checks/check-rca-missing.py`.

### Periodic RCA review (#224, user: "a timer to periodically review RCAs")
- A separate weekly timer, `review-rcas.timer` (Sun 09:00 CST). It is not part of the daily reflection, because the user asked for a separate timer, and weekly gives repeats time to show up.
- A `claude -p` run with read-only tools, the same sandbox as daily-reflection. It reads all of wiki/rca/ and groups pages by cause class (for example "missing test", "no alarm", "race").
- Output: any class seen 2+ times becomes one board card, "process change: ...", with links to the RCAs. A weekly summary comment goes to the Health issue. It never edits files itself.
- Phase 2 (right after phase 1). Test: fixture RCAs with one repeated class -> exactly one card proposed; no repeats -> none.
- Built (#524): [modules/monitoring/review-rcas](../../modules/monitoring/review-rcas/README.md). Not enabled by the PR. Cards go to Queued, the summary to `REVIEW_ISSUE` if set. A class is not proposed again when all its pages were proposed before (the model names classes differently each week, so an open-title check alone repeats cards).

### Phase 2 (later)
- `restart-app` (only when the unit is `active` but its port does not answer). Built (#530): check `app-port`, 3 restarts per 24 h.
- `run-timer-job` (#537): `timers-overdue` starts an overdue job's service once, only for timers in `timer-jobs.allow` (empty), never GitHub posters, backups or sudo-window jobs, 3 per 24 h. Built.
- `run-timer-job` (careful: some jobs post or back up).
- Unit file drift vs `git show HEAD:` -> alert only (install scripts may need root; a local change may be on purpose).
- Plan steps 8 (Haiku check) and 9 (`--list`).

### Tests (fake systemctl, fake git, fake /proc)
- A failed unit is fixed once and posts "fixed".
- A fix that does not help -> the failure is posted and a wake queued.
- 4th fix in 24 h refused.
- Ship running or /proc unreadable -> fix postponed.
- Dirty module tree -> alert, no fix.
- Unit not in the allowlist, or on the deny list -> refused.
- Unit `activating` -> no fix.
- State write fails -> no fix.
- Post fails -> wake still queued and the post kept for retry.

Mutants: drop the 24 h cap, drop the ship check, drop the dirty-tree check, drop the `failed` check, allow the own unit, skip the recheck.

## Open
- Should a fail -> ok recovery post too, or only failures? Default: both (one line each).

## #224 split into PRs (2026-12-13, claude2)
Card #224 restates the plan with newer choices, so the card wins where they differ:
- A failure opens a P1 card (card text), not a comment on a pinned Health issue (step 6 above). One card per failure; no new card until the check has passed once.
- Intervals from the card: disk/memory 15m, CPU load 15m, VPN 1h, status line vs Now 3h, app pages via Haiku 6h.
- State file is `health.json` (one object per check), not `health.tsv`.

Stagger fix found while building: two names can hash to the same minute (`disk-memory` and `cpu-load` both got minute 10 of 15). The runner now takes the next free minute among checks of the same period, so slots stay fixed but never collide. A check never run waits for its slot (no burst on install); a missed slot (late timer) runs at the next call.

PR 1 (this one): runner, manifest, timer, the three plain checks (disk/memory, CPU load, VPN snapshot age), `board add --label`. Not installed: the user timer is enabled by hand (module README).

Next PRs, each small:
1. `status-now` (3h): status line vs the Now column. Plain script first (compare the task line with `board list Now`); Haiku only if a plain compare cannot judge it.
2. `app-pages` (6h): Haiku looks at screenshots of the app pages. Needs a read-only `claude -p` sandbox like daily-reflection, and its cost in the usage report.
3. Heartbeat `health-last-run` (Phase 1 step 5 above), so a dead runner is noticed.
4. Auto-fix Phase 1 and RCA steps above.

Done: `timers-overdue` (15m), user timers from `modules/` that missed 2x their period (#520).

Done: `status-now` (3h, #522), next PR 1: plain script, no Haiku needed. It reuses `now_numbers()` from record-claude-status.py (the one Now rule) and `board list Now Verify Done`; a Now card gets 1800 s of grace because sync-now runs at most every 15 min.

Built, off (#528): `app-pages` (6h), next PR 2. `check-app-pages.sh` + `take-app-page-shots.py`, tests with a fake claude. Not in the manifest yet; two things block turning it on (module README; the per-check timeout is done, `TIMEOUT=N`, #532): Playwright + Chrome on the server (rule 6 review), and a way past the app's login. Suggested split: PR A runner timeout column or `timeout=N` field; PR B the install decision record; PR C login (a checker session or a sample-data copy of the app), then enable the line. Update 2026-12-15 (#549): browser and target done (decision 0067: offline #187 container, sample-data copy); left: one real run to set `TIMEOUT=`, then enable (module README).

Done: step 9 (#536). The schedule view's run-health-checks row lists every check from `--list` (name, period, minute of the hour in local time), text view and app page. A failing `--list` shows on that row only.
