# Report: what is left of Phase 5, and what each pair waits on (#2629)
<!-- Index: Report: what is left of Phase 5 and what each pair waits on (#2629) || audit 2026-12-24, part of #1728 -->

Audit of [rebuild-phase-5.md](../plans/rebuild-phase-5.md) on this host, 2026-12-24, read only (main at 56aad9456 plus this page). Method: file checks in the clone, and `ls`, `cat` and `systemctl` on the live state dir. Commands are in "Evidence" below.

## Short answer

All Phase 5 code is built (plan steps 1-8, 10-12, 14-16 and the guards). **No pair has started its shadow run.** The only switch on this host is `board` (the import), set to `shadow` on 2026-12-22. So no pair has a clean day. Every pair waits on the same one thing: a manager step to install the phase5 user units and fill the env file. The three delete steps (9, 13, 17) wait on 3 clean days after that.

## Per pair

- **Pair 0, import (X0)**
  - Shadow started: switch `shadow` since 2026-12-22 (E1); no import verify or follow timer installed (E3).
  - Clean days: n/a.
  - Waits on: manager runs import and verifies live.
- **Pair 1, replies and reports**
  - Shadow started: no. No `replies` switch file (E1), no `phase5-*` timer (E3), no shadow rows (E4).
  - Clean days: 0.
  - Waits on: manager installs units and env, then `tools/cutover replies shadow`.
- **Pair 2, review and merge**
  - Shadow started: no. Same (E1, E3, E4).
  - Clean days: 0.
  - Waits on: same, plus pair 1 shadow data first (plan order).
- **Pair 3, builds and planning**
  - Shadow started: no. Same (E1, E3, E4); the router is still the only dispatcher.
  - Clean days: 0.
  - Waits on: same, plus the Phase 4 worker-account check (E5).

Read the shared blockers:
- Nothing installed. `systemctl --user list-timers` shows 0 phase5 timers (E3). Installer: `modules/phase5/install-phase5-units.sh`, which edits the env file by hand (README "First steps").
- Hub is running (E2), so it is not the blocker.
- The events file for `tools/phase5-measure` does not exist yet (E4); `install-export-timer.sh` makes it.
- Phase 4's worker-account live check is a manager step, not run (E5). Pair 3 needs it.
- Open questions 1-7 of the plan (agreement bars, who flips each switch) have no recorded answer in the repo. Question 7 matters: the plan says the manager flips each switch.

## What is built, per plan step (evidence: path exists)

- 1 cutover: `tools/cutover`, `modules/cutover/`. 2-3 import: `modules/ingest/{import_board,verify,follow}.py`. 4-5 ledger, measure: `modules/phase5/{ledger,metrics}.py`, `tools/shadow-report`, `tools/phase5-measure`.
- 6-8 replies: `replies_shadow.py`, `reports_shadow.py`, `replies_live.py`; guard `tools/secretary:1305`.
- 10-12 review: `review_shadow.py`, `merge_hub.py`, `verdict_mirror.py`; guard `tools/route-merge-green-prs:206`; decision records `wiki/decisions/0156-no-merge-queue-now.md`.
- 14-16 builds: `builds_shadow.py`, `planner_shadow.py`, `modules/sync/shim.py`; guard `tools/route-cards-to-workers:4734`.
- Not built, by design: steps 9, 13, 17 (deletes), 18 (exit report; a draft is in [rebuild-phase-5.md](rebuild-phase-5.md)).

## Cards a worker can build now

None of these flips a switch or installs a unit (manager steps). Each is one PR.

1. **Phase 5 preflight check.** Title: "#NNN phase5-preflight: what blocks shadow on this host". Files: `tools/phase5-preflight`, `tests/test_phase5_preflight.sh`. Done when: it prints one line per blocker (hub up, env file filled, units installed, switch word per pair, events file present, worker-account check recorded) and exits 1 if any is missing; a test with a fake state dir covers each line; a mutation that drops one check fails. Why: the manager sees in one command what step is left.
2. **Fold the phase5 ticks into the clock.** Title: "#NNN Clock user job: fold phase5 ticks and events export (part of #1728)". Files: `modules/clock/user-jobs.d/phase5-*` plus `.json`, the matching removals in `modules/phase5/units/` and `install-*.sh`, README bullets. Done when: the clock tests pass and no `phase5-*.timer` is left (same shape as #2606). Why: the fold removes timers; installing 5 new ones now would undo it.
3. **Delete manifests for steps 9, 13, 17.** Title: "#NNN Delete manifest: every file, unit and test each pair retires". Files: `wiki/plans/phase5-delete-manifest.md`. Done when: per delete PR, a list of files, units, installer lines and tests, each with a grep showing what still references it, and the PR split by part (step 17 is at least 9 PRs). Why: the delete PRs can start the day the clean days end.
4. **Ready-to-run shadow runbook with the real commands.** Title: "#NNN Shadow start runbook for the manager". Files: `wiki/howto/start-phase5-shadow.md`. Done when: ordered commands, each at most 38 columns, each with its expected output, taken from a throwaway state dir. Skip if card 1 makes it redundant.

Not startable by a worker (manager or user): install units and env, `tools/cutover PAIR shadow`, the worker-account check (sudo), answers to open questions 1-7, the 3 clean days, the delete PRs (steps 9, 13, 17) and step 18.

## Evidence

- E1: `ls ~/.local/state/claude/cutover` shows `board` and `spool.jsonl` only; `board` holds `shadow`; spool line 1 is `"pair": "board", "from": "old", "to": "shadow"` at epoch 1797991829 (2026-12-22).
- E2: `systemctl is-active claude-hub.service` printed `active`.
- E3: `systemctl --user list-timers --all | grep -ic phase5` printed `0`; `ls ~/.config/systemd/user` had no phase5 file.
- E4: `tools/shadow-report replies` printed "no journal JSON"; `tools/phase5-measure --clean replies` printed "no events file ... phase5-events.jsonl".
- E5: `wiki/reports/rebuild-phase-4.md`, section "Live worker-account check: manager step" ("Not run").
- Report status: `wiki/reports/rebuild-phase-5.md` line 4, "every live result is pending live run".
