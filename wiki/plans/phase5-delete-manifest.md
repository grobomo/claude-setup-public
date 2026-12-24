# Plan: Phase 5 delete manifest, what each pair retires (#2636)
<!-- Index: Phase 5 delete manifest || files each pair retires -->
Topics: board-and-github workers testing

Status: proposed, part of #1728. Nothing is deleted here. This page is the one list that steps 9, 13 and 17 of wiki/plans/rebuild-phase-5.md work from. It does not replace the three retire lists (wiki/plans/retire-list-phase5-pair1.md, wiki/plans/retire-list-phase5-pair2.md, wiki/plans/retire-list-phase5-pair3.md, written 2026-12-21); it redoes them against main on 2026-12-24, because since then the clock took over the old timers (#2580, #2605, #2609, #2611, #2613): the units `qa-notes`, `github-review`, `queue-ask`, `claude-route-now` and `role-agent-planner` are now clock job files, and their old `.service` and `.timer` files are gone. A delete PR therefore removes a clock job file, not a unit.

How the paths were checked: every path in backticks below exists on main (`git ls-files PATH`; a test of this page re-runs that check, see the end). "Refs" are `git grep -l -e NAME -- . ':!wiki'` file counts on 2026-12-24: who still names it outside the wiki. A path with refs outside its own pair is not deleted until those are edited in the same PR.

Key: `safe when` is the condition the delete PR checks first. Every pair needs `tools/cutover PAIR new` and 3 clean days (`tools/phase5-measure --clean PAIR`) on top, so those two are not repeated.

## Phases

No worker card comes from this page: it is a list. The three delete PRs (steps 9, 13 and 17 of wiki/plans/rebuild-phase-5.md) are filed from that plan and work from this list.

## Rules for all three delete PRs

1. Order inside a pair: first edit the callers, then delete the callee, then the test and its conf in the same PR (`tools/run-local-tests` refuses a test no conf runs and a conf for a missing file).
2. A deleted clock job (`modules/clock/user-jobs.d/NAME` or `user-jobs-fast.d/NAME`, with its `NAME.json`) leaves its `modules/claude/continuous-work/retired-units.d/NAME` marker in place: the marker is what tells an installer to remove the old unit on a server. The `timers.tsv` row (`wiki/inventory/timers.tsv`) of a deleted job is removed in the same PR; a `retire` row stays only while its unit may still exist on a host.
3. Each PR greps its removed names over the repo (`git grep -n -e NAME -- . ':!wiki'`): the answer must be empty. Wiki history and lessons may keep the name.
4. The PR body lists each file, unit and timer row removed (step 9 wording). The manager removes the user units on the server (gsu run, changelog row).
5. Size: a deletion of one part may say `Size: one unit because deletion of one part`.

## Pair 1: replies and reports (step 9)

Order: P1-a, P1-b, P1-c, P1-d. Each is independent of the next except as noted.

### P1-a: qa-notes (clock job and tool)

- Delete: `modules/clock/user-jobs.d/qa-notes`, `modules/clock/user-jobs.d/qa-notes.json`, `tools/write-qa-notes`, `tests/test_clock_job_qa_notes.sh`, `tests/test_write_qa_notes.py`, `tests/test_qa_note_voice.sh` (check it tests the tool only), confs `tools/local-tests.d/clock-job-qa-notes.conf` and `tools/local-tests.d/write-qa-notes-1076.conf`.
- Edit in the same PR: `tools/board`, `modules/claude/continuous-work/README.md`, `modules/claude/continuous-work/install-continuous-work.sh`, `modules/claude/continuous-work/not-installed-units.txt`, `modules/claude/continuous-work/off-until-units.txt`, `modules/claude/continuous-work/tests/test_run_secretary.sh`, `tests/test_automated_notes_gate.sh`, `tests/test_card_repo_resolver_misc.sh`, `tools/local-tests.d/card-repo-resolver-misc.conf`, `tools/local-tests.d/phase5-replies-live-1872.conf`, `tools/local-tests.d/tools-misc.conf`, `tools/README.md`, `tests/claim-gate-posters.txt`, `tests/plain-writes-todo.txt`, `modules/phase5/report-tasks.json` (its `qa-notes` task must name the new owner, not the tool).
- Timers row: `qa-notes.timer` (retire, no-owner-after-rebuild) in `wiki/inventory/timers.tsv`.
- Refs: `git grep -l -e write-qa-notes -- . ':!wiki'` gives 21 files (the list above).
- Safe when: the reporter task `qa-notes` in `modules/phase5/report-tasks.json` ran clean 3 days and `tools/write-qa-notes` has no caller outside this list.

### P1-b: github-review (clock job)

- Delete: `modules/clock/user-jobs.d/github-review`, `modules/clock/user-jobs.d/github-review.json`, `tests/test_clock_job_github_review.sh`, `tools/local-tests.d/clock-job-github-review.conf`.
- Keep: `tools/github-review-report` and `tests/test_github_review_report.sh` (report-tasks.json names the tool as `ref`: it is the new path). `review-due` in `tools/secretary` stays.
- Timers row: `github-review.timer` (retire, hub-dispatcher-replaces).
- Refs: `git grep -l -e github-review.timer -- . ':!wiki'` gives 4 files.
- Safe when: the reporter task that runs `tools/github-review-report` is live.

### P1-c: reply wake and weekly note

- Delete: `modules/claude/continuous-work/run-weekly-process-note.sh`, `tools/draft-weekly-process-note`, `tests/test_draft_weekly_process_note.sh`, `tests/test_wake_replies_cutover.sh` and its conf `tools/local-tests.d/wake-replies-cutover-1878.conf`.
- Edit: the reply part of `modules/claude/continuous-work/wake-idle-claude.sh` (the file stays until pair 3), `modules/claude/continuous-work/tests/test_wake_idle_claude.sh`, `modules/claude/weekly-report/tests/test_weekly_report.sh` (the weekly job line), the idle-flag reader lines in `modules/claude/continuous-work/show-session-facts.sh` and `modules/claude/continuous-work/keep-working-on-stop.py` (name the flag file in the PR, `git grep -n idle` first).
- Refs: `git grep -l -e run-weekly-process-note -- . ':!wiki'` gives 7 files, `-e draft-weekly-process-note` gives 4.
- Safe when: #1878 is merged (no open PR edits these files: `gh pr list --json files`).

### P1-d: secretary clock job, run-secretary.sh, secretary units

Done (#2644): `secretary.service` and `secretary.timer` are deleted (guard: `tests/test_no_unit_files_cleanups_jobs.sh`).

- Delete: `modules/clock/user-jobs-fast.d/secretary`, `modules/clock/user-jobs-fast.d/secretary.json`, `modules/claude/continuous-work/run-secretary.sh`, `modules/claude/continuous-work/tests/test_run_secretary.sh`, `tests/test_clock_job_secretary.sh`, confs `tools/local-tests.d/clock-job-secretary.conf` and `tools/local-tests.d/secretary.conf` if it only tests the script (look first).
- Edit: `modules/claude/continuous-work/install-continuous-work.sh` (loops at lines 161 and 189, disable and rm lines 196 and 197), `modules/claude/claude-user/switch-claude-user.sh` (`UNITS=`), `modules/claude/continuous-work/tests/test_install_units.sh`, `modules/monitoring/heartbeat/check-heartbeat.py` (the `secretary-down` check reads `secretary-last-ok`, which only `run-secretary.sh` writes).
- Timers row: `secretary.timer` (fold, clock) and `queue-ask.timer` (fold, clock).
- Refs: `git grep -l -e run-secretary.sh -- . ':!wiki'` gives 10 files; `-e secretary.timer` gives 8.
- Safe when: collect, relay, `board qa-close` and the L2 triage each have a new home (the run does all four, see retire-list-phase5-pair1.md finding 1), and the heartbeat check is changed. Until then this PR does not happen: it is blocked, own card.

### Kept by pair 1 (do not delete)

`tools/secretary`, `tools/check-claims`, `tests/test_secretary_cutover.sh`, the `tools/report-*` tools, `tools/post-major-digest` (no reporter task replaces it, 10 refs), `tools/major_digest_rules.py`, `modules/claude/major-digest`, `modules/claude/continuous-work/remind-secretary-midturn.py` (break-glass, Phase 6), `modules/clock/user-jobs.d/queue-ask` (it serves the approval queue, not replies; `tools/local-tests.d/queue-ask-timer-683.conf` and `tests/test_clock_job_queue_ask.sh` stay), `modules/clock/user-jobs.d/ci-health`.

## Pair 2: review and merge (step 13)

Order: P2-a, then P2-b. Both small: pair 2 retires far less than the plan's step 13 title suggests (retire-list-phase5-pair2.md finding 1).

### P2-a: the review wake

- Delete (inside the file, which stays until pair 3): `review_wait()` and its call in `modules/claude/continuous-work/wake-idle-claude.sh` (lines 115 and 359 on 2026-12-24), the "Review queue" message and the `else` branch of the `is-new review` test.
- Edit: `modules/claude/continuous-work/tests/test_wake_idle_claude.sh` (the review-queue cases), `modules/claude/continuous-work/README.md`.
- Refs: `git grep -l -e review_wait -- . ':!wiki'` gives 2 files: the script and `tests/test_assignment.py`, which only has an unrelated test name.
- Safe when: `tools/cutover review` says `new` and the new reviewer does not read the router heartbeat `review` list (open question 1 of the pair 2 list).

### P2-b: the `old` switch cases of the merger

- Edit only: `tools/route-merge-green-prs` (the `old` return of `review_word()` and the `word != "old"` fallbacks, about 15 lines), `tests/test_route_merge_green_prs.sh`, `tests/test_merge_hub_verdicts.sh`. A protected path: own PR.
- Safe when: `tools/cutover review` is `new` for 3 clean days and the shadow ledger is no longer read (the `shadow` branch stays until then).

### Kept by pair 2 (do not delete)

`tools/review-worker-pr` (41 refs: `self-merge-pr`, `route-cards-to-workers` and `modules/review-agent/brief-manager-pr` run it), `tools/run-deep-review` (release tool), `tools/approve-pr`, `tools/hand-merge-pr`, `tools/grade-worker-pr`, `tools/self-merge-pr`, `tools/build-merge-batch`, `tools/route-merge-green-prs` itself, `modules/claude/continuous-work/claude-merge-sweep.timer` and `run-merge-sweep.sh`, the guards `modules/claude/continuous-work/guard-manager-ok.py`, `modules/claude/continuous-work/guard-protected-merge.py`, `modules/claude/continuous-work/deny-pipeline-actions.py`, the `.ok` code (`carry-pr-ok`). No unit and no `timers.tsv` row goes with pair 2: `claude-merge-sweep.timer` is `keep` (merger).

## Pair 3: builds and planning (step 17)

Order: prep, P3-1, P3-2, P3-3, then the router parts P3-4 to P3-9 last. The router is about 4,500 lines and its tests about 7,500, so it cannot go in one PR.

### Prep, before the cut-over of `builds`

- Readers of the router state (`router-heartbeat.json`, `routes.db`) check the switch: `tools/worker-alarm`, `modules/claude/office-watchdog/check-office.py`, `modules/monitoring/health-checks/checks/check-status-now.sh`, `modules/claude/continuous-work/keep-working-on-stop.py`. Otherwise the alarms report a dead router once it exits 0 (pair 3 list, finding 4).
- `tools/board` and `tools/check-queued-cards` stop calling `tools/dispatch-queued-cards`.
- The wake jobs that are not the router move to `modules/claude/continuous-work/run-merge-sweep.sh` first (pair 3 list, "Wake jobs: new homes"); `reap-worker-orphans` runs only inside the router block and stops silently otherwise.

### P3-1: route-now clock job

- Delete: `modules/clock/user-jobs-fast.d/claude-route-now`, `modules/clock/user-jobs-fast.d/claude-route-now.json`, `tools/route-if-run-ended`, `tests/test_route_if_run_ended.sh`, `tests/test_clock_job_claude_route_now.sh`, conf `tools/local-tests.d/clock-job-claude-route-now.conf` (and the line for `test_route_if_run_ended.sh` in `tools/local-tests.d/router.conf`).
- Timers row: `claude-route-now.timer` (retire, manager-session).
- Refs: `git grep -l -e route-if-run-ended -- . ':!wiki'` gives 6 files.
- Safe when: nothing outside the job calls `route-if-run-ended` (the job is its only caller).

### P3-2: planner

- Delete: `modules/clock/user-jobs.d/role-agent-planner`, `modules/clock/user-jobs.d/role-agent-planner.json`, `modules/clock/user-jobs.d/planner-run`, `modules/clock/user-jobs.d/planner-run.json`, `modules/claude/role-agents/refill-backlog-from-plans.py`, `tests/test_refill_backlog_from_plans.sh`, `modules/claude/role-agents/tests/test_refill_backlog_from_plans.sh`, `tests/test_clock_job_role_agent_planner.sh`, `tests/test_clock_job_planner_run.sh`, `tests/test_planner_builds_switch.sh`, confs `tools/local-tests.d/clock-job-role-agent-planner.conf`, `tools/local-tests.d/clock-job-planner-run.conf`, `tools/local-tests.d/route-planner-1114.conf`, `tools/local-tests.d/planner-builds-switch.conf`.
- Edit: `modules/claude/role-agents/install-role-agents.sh` (`NAMES=`), `modules/claude/role-agents/tests/test_install_role_agents.sh`, `tools/check-plan-phases.py` (names the script), the router default planner command.
- Keep: `modules/phase5/planner_shadow.py`, `modules/phase5/planner_tick.py`, `modules/runner/roles/planner.json` (the new planner).
- Timers rows: `role-agent-planner.timer` (retire), `planner-run.timer` (fold, clock), `phase5-planner-tick.timer` (retire: it is the new planner's shadow unit, remove its row only when the shadow ends).
- Refs: `git grep -l -e refill-backlog-from-plans -- . ':!wiki'` gives 13 files.
- Safe when: `modules/phase5/planner_shadow.py` met its agreement bar (0 `unsafe`, 0 `missing` without reason) for 3 days. Do `planner-run` only if it runs the same script (check its line 2).

### P3-3: dispatch-queued-cards

- Delete: `tools/dispatch-queued-cards`, `tests/test_dispatch_queued_cards.sh`, `tests/test_card_repo_resolver_dispatch.sh`, confs `tools/local-tests.d/card-repo-resolver-dispatch.conf` and its line in `tools/local-tests.d/router.conf`.
- Edit first (PR P3-3a): `tools/board`, `tools/check-queued-cards`, `modules/claude/continuous-work/wake-idle-claude.sh`, `tests/plain-writes-todo.txt`, `tests/claim-gate-posters.txt`.
- Refs: `git grep -l -e dispatch-queued-cards -- . ':!wiki'` gives 12 files.
- Safe when: P3-3a merged (no caller left).

### P3-4 to P3-9: the router, by function

- Delete, in this order: admission, `route-prs`, split and planner auto-split, fix-cap and orphan and p0 and standby, review-background and remote, the rest of `tools/route-cards-to-workers`.
- Files: `tools/route-cards-to-workers` (98 refs outside the wiki), `tools/route-prs` (66 refs), `tools/route_admission.py` (8 refs), `tests/lib/route-parts` (the part files), the route tests `tests/test_route_cards_to_workers.sh`, `tests/test_route_remote.sh`, `tests/test_route_fix_cap.sh`, `tests/test_route_admission.sh`, `tests/test_route_planner_default_cmd.sh` and the other `tests/test_route_*.sh` that exercise router code (list by part in the PR), and their confs: `tools/local-tests.d/router.conf`, `route-admission-660.conf`, `route-cards-switch.conf`, `route-fix-cap.conf`, `route-split-count.conf`, `route-prs-batch.conf` and the other `route-*.conf` files named by the same part.
- Keep (callers outside the router, pair 3 list finding 1): `tools/route-start`, `tools/route-stop`, `tools/route-act`, their tests (`tests/test_route_adapters.sh`, `tests/test_route_start_*.sh`, `tests/test_route_stop_orphans.sh`, `tests/test_route_reap.sh`) and confs (`route-start-*.conf`, `route-act-card-starts.conf`).
- `tools/route_admission.py` is blocked until the hub limiter has the same RAM floor and slots check, or `tools/propose-add-worker` and `tools/report-admission-shadow` go in the same PR.
- Edit: `.github/workflows/test-modules.yml` names `route-prs` and `dispatch-queued-cards`: a worker cannot push it, so it goes under "Needs the manager" in the PR body.
- Last PR writes `tools/cutover builds retired`.
- Safe when: P3-1 to P3-3 merged, the prep merged, `tools/cutover builds` is `new` for 3 clean days with workers busy at 80% or more.

### Not deleted by step 17 (Phase 6 or own cards)

`modules/claude/continuous-work/claude-wake.timer` and `claude-wake.service` (`timers.tsv`: retire, manager-session) with `wake-idle-claude.sh`: the wake script still runs the Wake button, flow alarms and idle flag. The delete conditions are the four in the pair 3 list ("claude-wake.timer: delete preconditions"). Also kept: the manager session, `tools/board`, `modules/sync/shim.py` once built, `tools/route-merge-green-prs`, `tools/retarget-stacked-prs`, `tools/check-queued-cards`, `tools/flow-line`, and everything under `modules/phase5/`, `modules/runner/` and `modules/hub/`.

## Order across pairs

Pair 1 P1-a to P1-c first (day 5), pair 2 (day 8), pair 3 last (day 11). P1-d and P3-4 onwards wait on the cards named in their `safe when` line. A pair's delete PR never starts before its own clean days, but its prep edits (callers) may merge earlier.

## Open questions

1. Are `tools/local-tests.d/secretary.conf` and `tests/test_qa_note_voice.sh` about the kept `tools/secretary` and the voice rules only? If yes they stay; the PR checks.
2. Does `planner-run` run the same planner script as `role-agent-planner`? If not it is not pair 3.
3. Who files the prep cards? Proposed: the manager, from this page.

## Sources

wiki/plans/rebuild-phase-5.md, wiki/plans/retire-list-phase5-pair1.md, wiki/plans/retire-list-phase5-pair2.md, wiki/plans/retire-list-phase5-pair3.md, wiki/inventory/timers.tsv, #1728, #1905, #1932, #1935, #2580, #2605, #2609, #2611, #2613.
