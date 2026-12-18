# Plan: office watchdog (#332)
<!-- Index: Office watchdog (#332) || reviewed; step 1 (dry-mode checker) built, [module](../modules/claude/office-watchdog/README.md) -->

Status: building: step 2 done 2026-12-17 (escalation on, decision 0107) and the CI job line (.github/workflows is protected) left. Steps 1, 3, 4, 5 built (#474, #476, #478, #471). Draft 2026-12-13 CST, revised after a fresh-subagent review (11 findings, folded in). From #262: a separate service (own timer, own log) that checks every Claude, manager and workers. Idle with work waiting -> wake it. No response after N wakes -> tell the router/secretary and post on the card. The user asked (#262) how it tracks everyone: one shared roster (see wiki/plans/vps2-workers.md).

## What exists today (do not duplicate)
- `tools/worker-alarm` (#275, wiki/plans/worker-idle-alarm.md): ROUTER DEAD, NO CARDS, START FAILS, PR CAP, STUCK PR, HUNG, CRASHED, LONG; own state/log, repeat interval, `ack`; silent when the router is off, STOP-ALL is set or limits are high. It runs from the Stop hook only, so it is silent when the manager is down.
- `start-claude-work.sh` (claude-work.timer, 5 min): restarts the manager when its lock is free, with back-off; writes `ALERT-claude-work` when it gives up.
- `wake-idle-claude.sh` (claude-wake.timer, 2 min): types a wake line when the manager is idle and items wait; logs `wake: woke Claude` in `claude-work.log`; removes `claude-idle` itself; runs the router (`timeout 960`).
- Router: heartbeat written at the end of a tick (can be ~16 min old while healthy); env `ROUTE_WORKERS`.

## Gaps this plan fills
- G1: worker-alarm only runs inside a live manager turn. Nobody checks when the manager is down or hung.
- G2: no proof that a wake worked (the manager started a turn).
- G3: no proof that a restart worked (new session active).
- G4: nobody notices when restarts were abandoned (`ALERT-claude-work`) or the GitHub relay is failing.
- G5: remote (VPS2) workers.
- G6: escalation outside the chat (a card comment) when the manager cannot act.

## Design
1. Script `modules/claude/office-watchdog/check-office.py` on its own user timer (5 min, `flock` so runs never overlap), log `STATE_DIR/watchdog.log` (JSON lines), latest results `STATE_DIR/watchdog.json`. It only checks and escalates; it never types into tmux and never starts workers.
2. Worker and router checks: it runs `tools/worker-alarm show` and reuses its results and thresholds (one alarm system, no second set of numbers). Remote rows come later via `worker-ctl status` (VPS2 plan step 6).
3. Manager checks:
   - M1 alive: `flock -n` on the manager lock (`~/.cache/claude/claude.lock`) fails = alive. `ALERT-claude-work` present = restarts abandoned (alarm at once).
   - M2 wake worked: for each `wake: woke Claude` line in `claude-work.log`, `status/claude.json` time must be newer within 5 min. Two misses in a row = "manager not responding".
   - M3 restart worked: after a `claude-work.starts` entry, a transcript in the project dir has a write within 5 min.
   - M4 relay: secretary `failing yes` or an outbox row unsent for 15 min.
4. Roster: one shared parser module (`tools/lib/roster.py`) used by the router, worker-alarm, stop-all and the watchdog. Until the VPS2 plan adds the roster file, it returns `ROUTE_WORKERS`.
5. STOP-ALL set: only one check runs: leftover `as-worker ... route-N` leaders or a held manager lock after `stop-all.status` says done -> alarm "stop did not finish". Everything else is silent.
6. Escalation, keyed by check + target, in `watchdog-state.json`:
   - 1st sighting: log only.
   - 2nd in a row: secretary item to the manager (only if the manager is alive; a hung manager skips this step, because `wake-request` is dropped when there is no idle file).
   - 3rd in a row, or manager down, or M4: one comment on the card (or #262) through the outbox. When the relay itself is down (M4), write `ALERT-watchdog` instead, which session facts show.
   - At most one comment per key per 6 h and 3 per day overall. A clear writes a "fixed" log line only.
7. Watchdog's own death: `wake-idle-claude.sh` (which does not depend on the manager) logs an alert when `watchdog.json` is older than 15 min; session facts show its age.
8. Daily score: `score-manager.py` reads `watchdog.log` (later step).

## Steps (each with a test)
1. `roster.py` (ROUTE_WORKERS only) + `check-office.py` in dry mode: fake STATE_DIR, fake lock, fake logs. Tests: each check, threshold edges, missing/malformed files, clock jump backwards, overlapping runs (flock), STOP-ALL half-done.
2. Dry run for one day on real data (manual timer-less runs from my turns, log only); read the log; tune.
3. Units + `install-continuous-work.sh` (all three unit lists and the removal list); the wake script's watchdog-age check; CI job.
4. Turn on escalation (secretary item, comment, caps). Tests for the ladder and the caps.
5. Remote rows once the VPS2 `worker-ctl status` lands.

## Progress
- 2026-12-14: step 1 built (PR for #332): `modules/claude/office-watchdog/check-office.py` with M1, M2, M3, worker-alarm reuse, streaks and log. Left out on purpose: `roster.py` (worker-alarm already reads `ROUTE_WORKERS`; a shared parser touches the router, so its own PR), M4, the STOP-ALL half-done check. Steps 2-5 open.
- 2026-12-14: #474 added the two left-out checks to step 1: M4 relay (`relay:failing` = secretary `failing yes` rule, `relay:unsent` = outbox row unsent 15+ min; secretary.db opened read-only) and Design 5 STOP-ALL half-done (`stopall:unfinished`; leaders from stop-all-claude's `leaders()`). Same streaks and log; no new alarm system. Steps 2-5 still open.
- 2026-12-14: design 8 built (PR for #477): `score-manager.py` adds a watchdog line (alarms by check, longest streak, OVER at 30+ min) read from `watchdog.log`; log format unchanged.
- 2026-12-14: #478 built step 4 in `check-office.py`, OFF by default (`WATCHDOG_ESCALATE=1` turns it on; off = one `would_escalate` log line per action, nothing sent): level 2 = secretary `add-local alert` item (skipped while the manager is down, noresponse or abandoned); level 3, manager down, or a `relay:*` key = one `say` comment on the worker's card, else #262; any `relay:*` key = `ALERT-watchdog` instead of the outbox. Caps in `watchdog-state.json`: one comment per key per 6 h, 3 per local day; a failed send is not counted. Level 1 stays log-only for every key (including manager down and relay), so one odd run never sends. Turn it on only after step 2's dry day is read. Steps 2, 3 and 5 still open.
- 2026-12-14: step 3 built (#476): `office-watchdog.service` + `.timer` in the module (5 min, `flock -n`), added to all three lists and the removal list in `install-continuous-work.sh`, age check in `wake-idle-claude.sh` plus a line in session facts, tests. Escalation stays off, so the timer is the one-day dry run of step 2. Still open in step 3: the CI job line (`.github/workflows/` is protected; the PR names it).
- 2026-12-14: #481 built design 7: `wake-idle-claude.sh` logs `ALERT watchdog stopped` and adds one secretary `add-local alert` item when `office-watchdog.timer` is enabled and `watchdog.json` is missing or older than 15 min (`WATCHDOG_MAX_MIN`), at most once per 6 h (stamp `watchdog-stale.alerted`); timer off or STOP-ALL = silent. Session facts show "Office watchdog: last run N min ago" (or "not installed"), with a WARNING over 15 min while the timer is enabled. It replaces #476's log-only check (one alarm, not two). Test: `continuous-work/tests/test_watchdog_age.sh`.

- 2026-12-14: design 4 done (#484): `tools/worker-alarm` takes its workers from the router's `roster()` (imported, not copied), local rows only; remote rows are check-office's job. `ROUTE_WORKERS` is the fallback (roster None, or import fails: one log line). The router's `roster()` is the shared parser, so no `tools/lib/roster.py`.
- 2026-12-14: step 2 dry day started 21:58 CST (timer installed, escalation off). Read `watchdog.log` after 2026-12-15 22:00 CST, then decide on `WATCHDOG_ESCALATE=1`.

## Risks
- Noise: dry day first, keyed caps, one comment per key per 6 h.
- Two alarm systems disagreeing: avoided by reading worker-alarm, not copying it.
- Watchdog dies: wake script + session facts check its age.

## Undo
`systemctl --user disable --now office-watchdog.timer`; remove the module dir, `roster.py` use stays (harmless), delete watchdog state files.

## Phases (each one worker card, in build order; "built: #N" marks a built step)

1. `check-office.py` in dry mode with M1, M2, M3, M4, the STOP-ALL half-done check and tests (built: #474).
2. Units, `install-continuous-work.sh` lists and the wake script age check (built: #476, #481).
3. Escalation ladder and caps, off by default (built: #478).
4. Remote rows: `check-office.py` reads each remote host through the router's `roster()` and `ssh()` (as `tools/stop-all-claude` does, #470) and checks the remote workers with the same thresholds. Fake-ssh tests: host down, host back, slow answer. Mutant: count an unreachable host as healthy. (built: #1116: ssh through the router's `ssh()`, HUNG and LONG for remote rows, host back and slow-answer tests; #471 had the first remote rows.)

Not in the list (need the user or the manager): reading the dry-day log and turning on `WATCHDOG_ESCALATE=1`, and the CI job line (`.github/workflows` is protected).
