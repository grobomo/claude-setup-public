# Retire list: Phase 5 pair 3 (builds and planning) (#1935)
<!-- Index: Retire list, Phase 5 pair 3 || exact files, units, tests of the old router, dispatch, planner and wake timer, with a PR split (part of #1728) -->
Topics: board-and-github workers testing

Status: proposed, for step 17 of wiki/plans/rebuild-phase-5.md (delete pair 3). Nothing is deleted here. Every path below was checked with `git ls-files` and `git grep -l` on origin/main on 2026-12-21; "refs" lists are `git grep -l` output (code and tests first, wiki pages left out unless they matter). Same format as retire-list-phase5-pair1.md.

Key to the "safe" line: yes = delete once `tools/cutover builds` says `new` and 3 clean days passed (step 17). no = keep, or a prior step is needed. wait = an open PR or card still edits the file. On 2026-12-21 no open PR touches any file named here (checked with `gh pr list --json files`), so no line says wait; recheck on the day.

## Findings that change the plan

1. `route-start`, `route-stop` and `route-act` are NOT router-only. They are adapters that other tools use: `tools/review-worker-pr` loads `route-start` as a module (`config()`, `plan_of()`); `tools/reap-worker-orphans` and `tools/as-claude2` call `route-stop`; `tools/answer-flag`, `tools/secretary`, `tools/duty-ledger`, `tools/audit-manager-role`, `tools/report-l1-dispatch`, `tools/setup-worker-account`, the L1 triage tool and the comms app call `route-act`; `tools/worker-alarm`, `tools/silent-watch`, `tools/stop-all-claude`, `tools/move-manager-cards`, `tools/check-process-evidence`, `tools/card_images.py` and `tools/worker_card.py` read `route-start`. Step 17 lists them as router code. They go only after each caller has a new home. Proposed: keep them in step 17 and give them their own card ("who starts a worker by hand after the router is gone": break-glass use, Phase 6).
2. `tools/route-prs` has only the router as a caller (`ROUTE_PRS_CMD` defaults to it at route-cards-to-workers lines 2110, 2128, 2782). The other hits are comments (`review-worker-pr` line 203, `guard-protected-merge.py`) or tests that fake it with `ROUTE_PRS_CMD` (test_merge_train.sh, cutover-review scenario): no tool reads that variable outside the router, so those lines are dead and go in the same PR. `tests/test_check_protected_paths.sh` and `test_self_merge_pr.sh` use the name `tools/route-prs` as a protected-path string: edit them, do not leave a path that no longer exists. So route-prs goes with the router.
3. `claude-wake.timer` is NOT empty after pair 3. `wake-idle-claude.sh` (435 lines) also runs `retarget-stacked-prs`, `route-merge-green-prs` (the merge sweep), `check-queued-cards`, the Wake-button request (`wake-request`) and the `flow-line` alarms, and writes the idle flag read by `show-session-facts.sh`, `keep-working-on-stop.py`, `check-status-now.sh` and the comms app. The plan's claim "nothing left to wake after pair 3" holds only for the router and dispatch calls. A separate `claude-merge-sweep.timer` (`run-merge-sweep.sh`) exists, but a check on whether it alone covers the merge, retarget and queue-check steps is needed first. Proposed: in step 17 only cut the router, dispatch and planner calls out of the wake script; delete the timer when the merge sweep, retarget, queue check and flow alarm each run elsewhere, or with the manager session in Phase 6 (retire-list-phase6.md section B lists the same readers).
4. Heartbeat and alarm checks read files the router writes (`router-heartbeat.json`, `routes.db`, `routes.db.lock`, the run log). If the router exits 0 on the switch, the files go stale and these report a dead router: `tools/worker-alarm` (reads `ROUTE_HEARTBEAT`), `modules/claude/office-watchdog/check-office.py`, `modules/monitoring/health-checks/checks/check-status-now.sh`, `modules/claude/continuous-work/keep-working-on-stop.py`, `flow-actions/run-flow-action.sh`, `run-merge-sweep.sh`, `tools/board`, `tools/secretary`, `tools/assignment.py`, `tools/check-assignment-consistency`, `tools/check-process-evidence`, `tools/retarget-stacked-prs`, `tools/draft-weekly-process-note`, and the comms app (`serve-comms-app.py` plus 8 of its tests). Each needs "when `builds` is new, read the hub instead, or skip" BEFORE the cut-over, not at the delete. This is a prep card; without it the cut-over files a false alarm. `modules/monitoring/heartbeat/check-manager-session.py` only matches the text of a route-merge-green-prs alert, so it is not affected.
5. `tools/dispatch-queued-cards` is called by `tools/board` and `tools/check-queued-cards` as well as the wake script. Both must stop first (own edit in the same PR; `tools/board` stays, so this is an edit, and the plan says the board tool stays for the sync shim).
6. `tools/route_admission.py` is imported by `tools/propose-add-worker` and `tools/report-admission-shadow`, with wiki/howto/router-admission-shadow.md and propose-add-worker.md. The admission idea (RAM floor, slots) is also in the new dispatcher's limiter; confirm there is a hub equivalent before deleting, or retire those two tools in the same PR.
7. The planner has two parts: the timer (`role-agent-planner`, installed by `install-role-agents.sh`, NOT `install-continuous-work.sh`) and the router's auto-split of a "Plan:" comment (inside `route-cards-to-workers`). `install-role-agents.sh` has the name in `NAMES=` (line 15), and `test_install_role_agents.sh` asserts the planner unit and the rewritten path: both need an edit. `tools/check-plan-phases.py` also names `refill-backlog-from-plans.py`.
8. `modules/phase5/planner_shadow.py` and `modules/runner/roles/planner.json` are the new planner; they stay. Do not delete anything under `modules/phase5/` or `modules/runner/`.
9. Size: the router test files alone are about 8,000 lines (list in C), the router 4,525. Step 17 is a deletion of several thousand lines; every PR below may say `Size: one unit because deletion of one part`.

## A. Router code

- `tools/route-cards-to-workers` (4525). Refs (code and tests): .github/workflows/test-modules.yml, wake-idle-claude.sh, flow-actions/run-flow-action.sh, keep-working-on-stop.py, sweep-needs-you.py, worker-p0-notice.py, office-watchdog/check-office.py, l1-support/triage-issue-with-l1, tools/board, check-queued-cards, check-remote-worker-status, gh_limit.py, grade-worker-pr, tests/test_flow_line.sh, test_now_orphans.py, test_silent_watch.sh, test_update_stale_pr_branch.sh, test_automated_notes_gate.sh, tests/plain-writes-todo.txt, tests/pain/rca-signals.json, tests/fixtures/recall-eval.json, the route tests in C, tools/local-tests.d/router.conf and about 8 other .conf files. Safe: yes after the cut-over and finding 4 are done. The workflow file edit (test-modules.yml) cannot be pushed by a worker: put the patch under "## Needs the manager" (worker-notes, #911).
- `tools/route-prs` (539). Refs: test-modules.yml, review-worker-pr, guard-protected-merge.py, the merge-sweep tests (test_merge_train.sh, test_merge_sweep_*.sh, test_self_merge_pr.sh, test_gh_call_cache.sh, test_gh_shim.sh, test_merge_hub_verdicts.sh), tests/harness/scenarios/cutover-review/run, tests/claim-gate-posters.txt. Safe: yes, with the router (finding 2); the comment lines in review-worker-pr and guard-protected-merge.py are edited in the same PR.
- `tools/route-start` (1076), `tools/route-stop` (312), `tools/route-act` (240). Refs: see finding 1; tests test_route_adapters.sh (763), test_route_start_*.sh (6 files), test_route_reap.sh, test_route_stop_orphans.sh, test_route_effort.sh, test_route_oom_adj.sh, test_p0_1420_simulated_failures.sh, test_reap_worker_orphans.sh. Safe: no, finding 1.
- `tools/route-if-run-ended` (170). Refs: claude-route-now.service (only caller), tests/test_route_if_run_ended.sh (111), router.conf. Safe: yes, with the route-now unit.
- `tools/route_admission.py` (375). Refs: propose-add-worker, report-admission-shadow, tests/test_route_admission.sh (279), test_propose_add_worker.sh (100), route-admission-660.conf. Safe: no until finding 6 is confirmed, so PR-4 is blocked on it (section E); the test_route_admission.sh deletion in section C happens only with PR-4.
- `tools/dispatch-queued-cards` (208). Refs: wake-idle-claude.sh, tools/board, tools/check-queued-cards, test-modules.yml, tests/test_dispatch_queued_cards.sh (186), test_card_repo_resolver_dispatch.sh (71), router.conf, card-repo-resolver-dispatch.conf, tests/plain-writes-todo.txt, tests/claim-gate-posters.txt. Safe: yes after the board and check-queued-cards edits (finding 5).
- `tools/route-merge-green-prs` (1644): NOT on the pair 3 list and not retired here. It is the merge sweep (pair 2 file) run by the wake script and `run-merge-sweep.sh`. Keep.

## B. Units and installer lines

- `modules/claude/continuous-work/claude-route-now.service` and `.timer` (16, 11). Refs: install-continuous-work.sh, route-if-run-ended, wiki/inventory/timers.tsv (verdict retire), retire-howto. Installer: check lines 164 and 196 (the unit loops) for the name (`git grep -n claude-route-now` shows the exact lines on the day), the disable line 203 and the `rm -f` line 204. Tests: modules/claude/continuous-work/tests/test_install_units.sh and modules/monitoring/health-checks/tests/test_unit_path_audit.sh (edit). Safe: yes.
- `modules/claude/role-agents/role-agent-planner.service` and `.timer` (12, 11). Refs: install-role-agents.sh (`NAMES=`), README.md, tests/test_install_role_agents.sh, timers.tsv (retire, hub-dispatcher-replaces). Safe: yes, after `planner_shadow` has run its 3 clean days (agreement bar of the plan).
- `modules/claude/role-agents/refill-backlog-from-plans.py` (285). Refs: role-agent-planner.service, README.md, tests/test_refill_backlog_from_plans.sh (37), modules/claude/role-agents/tests/test_refill_backlog_from_plans.sh (137), test_install_role_agents.sh, route-cards-to-workers (default planner command, test_route_planner_default_cmd.sh), tools/check-plan-phases.py (edit), route-planner-1114.conf, wiki/plans/auto-refill-queue.md. Safe: yes, in the same PR as the timer; remove the router's reference first (router goes in the same series).
- `claude-wake.service` and `.timer` (13, 11), `wake-idle-claude.sh` (435): see finding 3. Refs of the timer: switch-claude-user.sh (`UNITS=` line 16), claude-user/tests/test-user-move-on-throwaway-host.sh, install-continuous-work.sh (header lines 30-31, loops 164 and 196, disable 203, `rm -f` 204), show-session-facts.sh, comms-app (serve-comms-app.py, README), tools/worker-alarm, tests/test_check_protected_paths.sh, and wiki runbooks (alarm-runbook, retire-old-system, self-merge-worker-prs, reap-worker-orphans). Tests: test_wake_idle_claude.sh, test_watchdog_age.sh, test_work_hooks.sh, test_wake_replies_cutover.sh. Safe: no for the timer in step 17 (finding 3); yes only for removing the router, dispatch and planner calls from the script.
- Installer lines to remove in step 17: only the route-now and planner names above. `claude-wake` stays in the loops. Also edit `worker-user-units.txt` only if a slice name goes (it lists worker slots, not router units: leave).

## C. Tests that must go or change in the same PRs

- Delete with the router (about 7,500 lines): tests/test_route_cards_to_workers.sh (499), test_route_remote.sh (399), test_route_fix_cap.sh, test_route_approved_held.sh, test_route_assignment_check.sh, test_route_cards_hold_after_move.sh, test_route_cards_switch.sh, test_route_limit_reset.sh, test_route_orphan_review.sh, test_route_p0_*.sh (3), test_route_planner_default_cmd.sh, test_route_pr_files_repo.sh, test_route_prefetch_prs.sh, test_route_prs_*.sh (9), test_route_reddit_broker.sh, test_route_review_background.sh, test_route_split_*.sh (2), test_route_target_pr.sh, test_route_worker_ticks.sh, test_route_admission.sh, and tests/lib/route-parts/ (part-timeout, part2 to part6, about 1,560 lines). Plus their conf lines in tools/local-tests.d: router.conf (edit: other lines stay), route-*.conf (30 files), `route-add-worker-662.conf`, `route-admission-660.conf`.
- Keep (they test kept adapters): test_route_adapters.sh, test_route_start_*.sh, test_route_stop_orphans.sh, test_route_reap.sh, test_route_effort.sh, test_route_oom_adj.sh, test_route_merge_green_prs.sh (merge sweep).
- Not route tests but edit: modules/claude/continuous-work/tests/test_install_units.sh, test_unit_path_audit.sh, test_install_role_agents.sh, test_flow_line.sh, test_silent_watch.sh, test_now_orphans.py, test_update_stale_pr_branch.sh, test_stop_all_claude.sh, tests/plain-writes-todo.txt, tests/claim-gate-posters.txt (remove names that go), the wake tests, and comms-app tests that fake router-heartbeat.json.
- Not deleted (names looking like routes): modules/comms-app/tests/*_route.py, modules/hub/routes.py, tests/hub/test_status_route.py (HTTP routes, unrelated).
- Orphan check: tools/run-local-tests refuses a test no conf runs and a conf for a missing file, so each PR must remove both.

## D. What stays for Phase 6

The manager session itself, the flag files (`claude-idle`, `wake-request`), the Stop-hook loop (`keep-working-on-stop.py`, `mark-board-working.sh`, `require-task-line.py`), `tools/board` (the sync shim calls `tools/board move`), the shim's caller `modules/sync/shim.py`, `claude-wake.timer` and `wake-idle-claude.sh` until the finding 3 steps have a new home, `route-start`, `route-stop` and `route-act` (finding 1), `route-merge-green-prs` and `run-merge-sweep.sh`, `tools/retarget-stacked-prs`, `tools/check-queued-cards`, `tools/flow-line`, and all of `modules/phase5/`, `modules/runner/`, `modules/hub/`.

## E. Proposed PRs (each under about 400 changed lines; deletes count)

0. Prep (a) "Readers of the router state check `builds`" (finding 4): worker-alarm, check-office.py, check-status-now.sh, comms app, keep-working-on-stop.py. About 250 lines; needs a card per reader group if bigger. Before the cut-over.
0. Prep (b) "Stop board and check-queued-cards calling dispatch-queued-cards" (finding 5). About 60 lines.
1. PR-1 "Retire route-now unit and route-if-run-ended": 2 unit files, the tool, its test and conf, installer and test_install_units lines. About 330 lines.
2. PR-2a "Retire the planner script": `modules/claude/role-agents/refill-backlog-from-plans.py` (301), `tests/test_refill_backlog_from_plans.sh` (37) and its conf. About 345 (measured with wc -l).
3. PR-2b "Retire the planner timer": 2 units, `tests/test_planner_builds_switch.sh` (30), `install-role-agents.sh` name, README, `check-plan-phases.py` edit. About 150 (estimate; units not measured). Needs PR-2a merged first.
4. PR-3a "Stop callers of dispatch-queued-cards": the second test, confs, board and check-queued-cards edits, wake script call. About 100 (estimate).
5. PR-3b "Retire dispatch-queued-cards": `tools/dispatch-queued-cards` (208) and `tests/test_dispatch_queued_cards.sh` (186). About 395 (measured), deletions only. Needs PR-3a merged first.
6. PR-4 to PR-9 "Retire the router tests by part": the router (4,525) cannot go in one PR. Split by function, each with its tests: (4) admission, BLOCKED until finding 6 is confirmed (a hub equivalent of the RAM floor and slots limit exists, or propose-add-worker and report-admission-shadow are retired in the same PR); if not confirmed, skip PR-4 and move the admission code to Phase 6 (`route_admission.py`, its test, propose-add-worker and report-admission-shadow); (5) `route-prs` with its 9 tests (test_route_prs_*.sh) and confs; (6) split and planner auto-split code and tests; (7) fix-cap, orphan, p0 and standby code and tests; (8) review-background and remote; (9) the remaining router body, `route-parts/`, `router.conf`, the wake script call, the workflow patch under "Needs the manager". Each says `Size: one unit because deletion of one part`.
5. Own cards, not step 17: route-start/stop/act (finding 1), `claude-wake` (finding 3), `retarget-stacked-prs` and `check-queued-cards` homes.

Each delete PR runs `tools/run-local-tests` and greps its removed names across the repo (must be empty outside wiki history and lessons). The units are removed from the server by the manager (a changelog row), as step 17 says. Write `tools/cutover builds retired` in PR-9, the last.

## Wake jobs: new homes (#1956)

Read from `wake-idle-claude.sh` (435 lines) and `run-merge-sweep.sh` (32 lines) on 2026-12-21. The merge-sweep timer runs only: retarget, merge sweep, main-red. Everything else in the wake tick has no second home yet. "MS" = a new step in `run-merge-sweep.sh`. "P6" = stays with the manager session, retire-list-phase6.md section B.

```
JOB               NOW IN MS?  HOME
----------------  ----------  ------
retarget stacked  yes         MS
merge sweep       yes         MS
main-red check    yes         MS
queue check       no          MS
reap orphans      no (1)      MS
lint-env-files    no          MS
board snapshot    no          MS (2)
board lint daily  no          MS
flow alarms       no          MS (3)
watchdog alert    no          MS
router run        no          step 17
dispatch sweep    no          step 17
router history    no          step 17
STOP-ALL check    no          MS + P6
secretary line    no          hub (4)
review line       no          hub (4)
Wake button       no          P6 (5)
MANAGER-OFF       no          P6
idle flag         no          P6 (6)
asleep /exit      no          P6
type line, start  no          P6
```

Notes:

1. `reap-worker-orphans` runs only inside the `ROUTE_ENABLED` block (lines 242-245). When step 17 cuts the router out, it silently stops. It must move first.
2. The snapshot is read by `show-session-facts.sh` in the manager session. MS keeps it fresh until P6 removes the readers.
3. A flow alarm today wakes the manager with a line. In MS it files a secretary alert (`add-local alert`, as the watchdog alert does) and keeps the 60 min repeat stamp. The manager session reads it from there.
4. Skipped already when `replies` or `review` is `new` (lines 317, 347). The code goes with the wake script, no new home needed.
5. `hub_wake.py` in the comms app is a live feature: its own card (retire-list-phase6.md).
6. The idle flag is written by the Stop hooks (`keep-working-on-stop.py`, `mark-board-working.sh`) and read by wake, `show-session-facts.sh`, `check-status-now.sh` and the comms app. Nothing in MS needs it. It lives and dies with the manager session.

### The one PR that moves the missing jobs

Proposed card: "Merge-sweep timer takes the wake jobs that are not the router". Edits `run-merge-sweep.sh` only, plus a test: new steps queue check, reap orphans, env lint, board snapshot, board lint, flow alarms, watchdog alert, each behind its own `*_ENABLED` flag copied from `claude-wake.env`, each with `timeout`. Keep the wake copies until it is live, then drop them in the step 17 PR. About 150 lines with the test. The manager files the card (a worker cannot).

### claude-wake.timer: delete preconditions

Step 17 does NOT delete the timer. Delete it only when all hold:

1. The PR above is merged and live, and the merge-sweep log shows each new step at rc 0 for 3 days.
2. `tools/cutover builds`, `replies` and `review` are all `new` (so the router, secretary and review lines are dead).
3. Phase 6 has replaced the manager session wake: Wake button (`hub_wake.py`), idle flag readers, MANAGER-OFF, asleep, start-claude-work.
4. `switch-claude-user.sh`, the installer loops and `worker-alarm` no longer name the unit (finding 3 list).

Until 3 holds, step 17 only cuts the router, dispatch and planner calls out of the script.

## Phases

No buildable steps here: this is a proposal list. The deletes are made by the PRs in section E, filed after approval.

## Open questions

1. Does step 17 keep route-start, route-stop and route-act as break-glass tools (finding 1)? Proposed yes.
2. Where do merge sweep, retarget, queue check and flow alarms run once the wake script loses the router (finding 3)? A new card, before the timer is deleted.
3. Which Phase 5 step owns the heartbeat readers (finding 4)? Proposed: a prep card before the cut-over of `builds`.
