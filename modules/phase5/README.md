# modules/phase5

<!-- Index: modules/phase5 README || shadow compare, ledger and clean-day measure for the Phase 5 cut-over -->

The shadow and measure parts of the rebuild's Phase 5 (#1728, plan: wiki/plans/rebuild-phase-5.md). A pair of roles first runs in shadow: the new part decides what it would do, writes nothing real, and each decision is compared with what the old part did. The result is a ledger row. When the ledger passes its gate, the manager flips the pair with `tools/cutover` (see modules/cutover/README.md), and then clean days are measured.

## Files

Ledger and measure:
- `ledger.py`: the shadow ledger: row classes (match, differs, missing, extra, unsafe, invalid), the cut-over gate, and the no-write outbox. `tools/shadow-report PAIR` prints counts and the gate result; unset `--min-match` and `--floor-hours` take the pair's runbook values (`ledger.RUNBOOK`, #3856).
- `metrics.py`: the four targets (reply p95, OK-to-merged p95, workers busy, oldest user item) and the clean-day verdicts. A window with zero samples for a pair metric (reply or merge n=0, busy with no ready time) is dirty with reason `no data: NAME` (#3308). `tools/phase5-measure` calls it.
- `events_export.py`: builds the hub events file that `phase5-measure` reads (`tools/phase5-export-events`). It maps cutover journal flips to `switch_flip` and hub `/events` (paged) to `task_ready`, `task_started`, `lease_start`, `lease_end`, `pain_open`, `pain_close` (decision 0218). Gaps: `pain_open` has no owner, a lease slot is the claiming agent. `manager_wait`/`manager_done` (the manager-wait meter, #4067, read by `modules/pain/detect-manager-wait`) come only from `phase5-events` journal entries so far.
- Measure types without a source: `verdict_ok` (the hub verdict event holds no verdict and no pr), `merged`, `watchdog_restart`.
- break-glass uses come from the hub journal: cutover.guard writes a break_glass entry (task cutover:PAIR, #3304), the export maps it to a break_glass{pair} event (#3314, part of #1728).
- `pending_moves.py`: logs moves into and out of the board column "Pending approval", as input to the events file.

Shadow compares (pure, no write):
- `replies_shadow.py`: new reply draft against what the manager did.
- `reports_shadow.py`: new report output against the old report timer's.
- `review_shadow.py`: the reviewer's hub verdict against the manager's review, per PR and head sha.
- `builds_shadow.py`: the cards the new dispatcher would start against what the router started.
- `planner_shadow.py`: the cards the new planner would file against what the old one filed.

Ticks (one pass each, do nothing unless the pair's switch reads `shadow`):
- `shadow_tick.py`: the replies tick.
- `replies_new_tick.py`: the replies tick under new: makes hub reply tasks for waiting comment and issue items (card MQ, #3302).
- `review_tick.py`: the review tick.
- `review_new_tick.py`: the review tick under new: one hub reviewer task per open worker PR head with CI started (role reviewer, pr, head, due in 60 min, key review-PR-HEAD); a rerun adds none, old and shadow add none (card 3338, #1728). Wrapper: `tools/run-phase5-review-new-tick`.
- `builds_tick.py`: the builds tick.
- `planner_tick.py`: the planner tick. A missing, unreadable or over-2-h-old would-file writes one invalid row a day (not a silent skip); every skip line goes to stderr (#3075). The 1-min clock job `phase5-planner-would-file` ([../clock/user-jobs-fast.d](../clock/user-jobs-fast.d/README.md)) makes the would-file, then runs `planner_inputs.py check`.
- `planner_inputs.py`: makes the two inputs of the planner tick, and the daily "invalid" row when they are unset.

Live path after the flip:
- `replies_live.py`: hub reply tasks and the real outbox, which writes only when the switch is `new`.
- `merge_hub.py`: the merger asks the hub for the verdict of the current head sha (fails closed).
- `verdict_mirror.py`: posts the hub verdict to GitHub as the review the guards read.
- `report-tasks.json`: the reporter task definitions.

Install:
- `install-phase5-units.sh`: installs the board follower timer and the env file (no root).
- `phase5-shadow.env.template`: the env file copied once, never overwritten.
- `start-clock-job`: starts one tick as a transient user unit capped by RuntimeMaxSec, as the claude-hub group, only when its switch is shadow (#2641, decision 0203).
- The five ticks (replies, review, builds, planner every 10 min, events export; the rest every 5 min) are clock jobs `phase5-*` in [../clock/user-jobs-fast.d](../clock/user-jobs-fast.d/README.md); the old `units/` dir is gone (#2641).

## First steps

Install the board follower and env file (no root):

```
M=modules/phase5
bash $M/install-phase5-units.sh
```

Then edit the env file it prints (`phase5-shadow.env`). Nothing acts until a pair's switch reads `shadow` (`tools/cutover PAIR shadow`). It worked if `systemctl --user list-units 'clock-phase5-*'` shows a run after a switch reads shadow and `tools/shadow-report PAIR` prints counts.
