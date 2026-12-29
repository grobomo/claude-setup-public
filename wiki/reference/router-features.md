# Router feature list and dispatcher parity (#3991)
<!-- Index: Router feature list and dispatcher parity || what the router does, and what the dispatcher still lacks (part of #1728) -->

## In plain words

The router (the `tools/route-*` files) does a lot more than hand out cards. This page lists each thing it does, where the code is, why it exists, and which dispatcher part (modules/runner, modules/phase5, modules/cutover) does the same. A row with `gap` has no dispatcher part yet. Phase 5 must not cut over `builds` (see [rebuild-phase-5.md](../plans/rebuild-phase-5.md), exit check E5) while a gap row is open.

What the dispatcher has today: it picks ready tasks, applies the card label rules, counts failed attempts, asks the limiter, starts a run, and stops a run. What it lacks: fix, rebase and wake runs on PRs, the P0 all-hands mode and auto-split, flag handling, the Reddit broker, the stop-all switch, alerts, board side effects and the merge sweep itself.

How to read a row: the line `Source` points at the router code. The line `Dispatcher` is a path:line, or `gap NAME`. When a gap is built, replace `gap NAME` with the path:line and the test passes with one gap fewer. Line numbers drift; `tests/test_router_features_page.sh` checks only that every `tools/route-*` file is named here.

Row format: a heading, then `Source:`, `Why:` and `Dispatcher:` lines. The test counts lines that start with `- Dispatcher: gap`.

## Rows

### 1. Hand out cards
- Source: tools/route-cards-to-workers:2832 (launch), step 3 of its header
- Why: each idle worker gets the top Queued card (priority, pin, number); the row is written before the start (#239)
- Dispatcher: modules/runner/dispatch.py:145 (one_pass), modules/runner/limiter.py:91 (order)

### 2. Which cards may start
- Source: tools/route-start:1 (refuses manager or blocked), tools/route-cards-to-workers:1 (step 4)
- Why: the manager label means a human decides; blocked means waiting on a PR (#830, #870)
- Dispatcher: modules/sync/taskcard.py:19 (builder_skip, one rule for both)

### 3. Admission (limits, RAM, slots)
- Source: tools/route-cards-to-workers:2056 (limits_high), tools/route-cards-to-workers:2149
- Why: do not start a run the host or the account cannot carry; caps are off by default (decision 0072)
- Dispatcher: modules/runner/limiter.py:36 (decide), modules/runner/limiter.py:101 (usage_hit)

### 4. Open-PR cap per worker
- Source: tools/route-cards-to-workers:1 (step 3, ROUTE_MAX_OPEN_PRS)
- Why: PRs must not stack up unreviewed; unset today (decision 0108)
- Dispatcher: modules/phase5/builds_shadow.py:34 (unsafe_reason: an open PR on the card)

### 5. Failure count and give-up
- Source: tools/route-cards-to-workers:1977 (end_cause), step 1 of its header
- Why: a run that ends without a PR counts a failure; at 2 the label goes, the card stops looping
- Dispatcher: modules/runner/dispatch.py:72 (attempts), modules/runner/dispatch.py:69 (MAX_ATTEMPTS 3, a different number)

### 6. Start a worker run
- Source: tools/route-start:1 (prompt, as-worker, timeout 3600, own scope)
- Why: workers hold no tokens; card text goes in fenced as data
- Dispatcher: modules/runner/dispatch.py:124 (start_run_task), modules/runner/run-task:156 (build_argv)

### 7. Stop one run
- Source: tools/route-stop:1
- Why: kill the process group as the worker, then SIGKILL; refuse a pid that is not the route (#809)
- Dispatcher: modules/runner/run-task:357 (stop_run: its own child only)

### 8. Stop all (STOP-ALL file, --stop-all, --stop-one)
- Source: tools/route-cards-to-workers:4093 (stop_all), tools/route-cards-to-workers:959 (stop_file)
- Why: one switch to halt every worker and save their work first
- Dispatcher: gap STOP-ALL (dispatch.py reads no stop file)

### 9. Run ended: pick the cause
- Source: tools/route-cards-to-workers:1977 (end_cause), tools/route-if-run-ended:81
- Why: PR opened, PR merged, no PR, usage-limit message: each moves the card differently (#331, #676)
- Dispatcher: modules/runner/outcome.py:79 (finish); usage limit: modules/runner/limiter.py:101 (partial)

### 10. Flags from a worker (FLAG, FLAG USER, DONE ALREADY)
- Source: tools/route-cards-to-workers:1671 (flag), tools/route-cards-to-workers:1900 (save_flag)
- Why: a stuck worker hands the card back with one line; the manager or user answers (#275, #333, #2017)
- Dispatcher: gap FLAGS (the hand-off JSON has no flag kinds)

### 11. Fix, rebase and wake runs on a PR
- Source: tools/route-cards-to-workers:350 (MAX_FIXES), tools/route-cards-to-workers:352 (MAX_REBASES), tools/route-cards-to-workers:3769 (wake), tools/route-prs:1 (fix, changes)
- Why: red CI, a conflict or a change request is fixed by the same worker, capped so it cannot loop (#547, #667, #437)
- Dispatcher: gap PR-FIX-RUNS (the dispatcher starts card runs only)

### 12. Review of a green PR
- Source: tools/route-cards-to-workers:2281 (review_job), tools/route-merge-green-prs:269
- Why: a PR gets a verdict before merge, once per head commit (plan step 3b)
- Dispatcher: modules/runner/roles/reviewer.json:1, modules/runner/dispatch.py:44 (reviewer -> review)

### 13. Review of an orphan PR
- Source: tools/route-cards-to-workers:3955 (orphans), tools/route-prs:511 (--open)
- Why: a PR on a worker branch with no route row would never be looked at (#699)
- Dispatcher: gap ORPHAN-PRS (who creates the reviewer task for a PR with no card run)

### 14. Reddit broker
- Source: tools/route-cards-to-workers:3370 (reddit_ask)
- Why: workers have no Reddit login; a quarantined reader answers "Reddit-query:" lines (decision 0071)
- Dispatcher: gap REDDIT-BROKER

### 15. Sensitive-word hint and browser check
- Source: tools/route-start:1098 (hint_only), tools/route-start:1109 (browser_only)
- Why: a card that mentions sudo or publish goes to an exam-passed worker, a UI card to a host with RAM (#290, #408, #993)
- Dispatcher: gap CARD-HINTS

### 16. P0 all-hands mode
- Source: tools/route-cards-to-workers:1114 (p0_dir), tools/route-cards-to-workers:1264 (p0_standby_check), tools/route-cards-to-workers:5391 (p0_stale)
- Why: a P0 card stops other work (with 60 s to save), standby workers wait, stale P0 raises a flag (#382, #554, #555)
- Dispatcher: gap P0-MODE (modules/runner/p0_step.py:88 picks delegate step keys, a different job)

### 17. P0 auto-split
- Source: tools/route-cards-to-workers:5281 (split_start), tools/route-cards-to-workers:4339 (split_make)
- Why: a read-only run splits a P0 card into p0-of-N cards, capped per hour (#556, #1593)
- Dispatcher: gap P0-SPLIT

### 18. Untriaged and starved alerts
- Source: tools/route-cards-to-workers:699 (untriaged), tools/route-cards-to-workers:731 (starved)
- Why: a card nobody owns, or an idle worker with cards waiting, must show up (#343)
- Dispatcher: gap ROUTER-ALERTS (limiter pains exist, not these two)

### 19. Heartbeat file
- Source: tools/route-cards-to-workers:611 (beat)
- Why: the comms app, the merge sweep and the shadow read it
- Dispatcher: modules/runner/heartbeat.py:1

### 20. Board and card side effects
- Source: tools/route-act:159 (note, ask, move, now, agent, status, release, block, verify, adopt, unlabel)
- Why: every card move and note, safe to repeat after a half failure (#239, #357, #1416)
- Dispatcher: modules/sync/shim.py:76 (board_move only); gap BOARD-EFFECTS for notes, asks, block, verify, adopt

### 21. PR facts (state, checks, conflict, asks)
- Source: tools/route-prs:1
- Why: one read-only view of a worker's PRs for the router and the sweep (#312, #340, #1390)
- Dispatcher: gap PR-FACTS (the hub holds a pr field only through board.update entries)

### 22. Merge sweep
- Source: tools/route-merge-green-prs:1 (gates, send-back, update-branch, verify card after merge)
- Why: green worker PRs merge without the manager session (#324)
- Dispatcher: modules/phase5/merge_hub.py:76 (verdict source only; the sweep stays); gap MERGE-SWEEP (plan steps 5-11 and 5-12)

### 23. Run-ended nudge
- Source: tools/route-if-run-ended:156 (main)
- Why: a hand-off waits about 1 minute, not one wake cycle (#1464)
- Dispatcher: modules/runner/runner.timer.draft:8 (every minute), modules/phase5/replies_live.py:212 (wake_dispatch)

### 24. Park a stale dirty checkout
- Source: tools/route-start-park:1
- Why: a leftover dirty tree must not poison the next run; stash, never delete (#2647)
- Dispatcher: gap CHECKOUT-PARK

### 25. Remote workers
- Source: tools/route-cards-to-workers:184 (ROUTE_REMOTE roster), tools/route-if-run-ended:64 (remote_status)
- Why: workers on other hosts take cards over ssh (#1485)
- Dispatcher: gap REMOTE-WORKERS (free_account at modules/runner/dispatch.py:96 knows local accounts only)

### 26. Cut-over switch and held cards
- Source: tools/route-cards-to-workers:1 (switch guard planned in plan step 5-16)
- Why: one switch per pair, switch back in one tick
- Dispatcher: modules/cutover/cutover.py:177 (release_builds), modules/cutover/cutover.py:130 (guard)

## Files covered

Every `tools/route-*` file has its own line here, and a row above cites it. The test fails when a file has no line.

- tools/route-act
- tools/route-cards-to-workers
- tools/route-if-run-ended
- tools/route-merge-green-prs
- tools/route-prs
- tools/route-start
- tools/route-start-park
- tools/route-stop

## Open gap cards

The names after `gap` above are the cards to file. The worker that wrote this page could not file them (board not readable with a worker token); the PR body lists their text under "Needs the manager". File each with `tools/board add Queued TITLE -F FILE`, then put its number next to the gap name here.

## Sources

- Decisions 0052, 0071, 0072, 0108 in wiki/decisions.
- Router header comments (the file paths above).
- Plan: [rebuild-phase-5.md](../plans/rebuild-phase-5.md); card #3991, part of #1728.
