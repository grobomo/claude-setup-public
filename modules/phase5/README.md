# modules/phase5

<!-- Index: modules/phase5 README || shadow compare, ledger and clean-day measure for the Phase 5 cut-over -->

The shadow and measure parts of the rebuild's Phase 5 (#1728, plan: wiki/plans/rebuild-phase-5.md). A pair of roles first runs in shadow: the new part decides what it would do, writes nothing real, and each decision is compared with what the old part did. The result is a ledger row. When the ledger passes its gate, the manager flips the pair with `tools/cutover` (see modules/cutover/README.md), and then clean days are measured.

## Files

Ledger and measure:
- `ledger.py`: the shadow ledger: row classes (match, differs, missing, extra, unsafe, invalid), the cut-over gate, and the no-write outbox. `tools/shadow-report PAIR` prints counts and the gate result.
- `metrics.py`: the four targets (reply p95, OK-to-merged p95, workers busy, oldest user item) and the clean-day verdicts. `tools/phase5-measure` calls it.
- `events_export.py`: builds the hub events file that `phase5-measure` reads (`tools/phase5-export-events`).
- `pending_moves.py`: logs moves into and out of the board column "Pending approval", as input to the events file.

Shadow compares (pure, no write):
- `replies_shadow.py`: new reply draft against what the manager did.
- `reports_shadow.py`: new report output against the old report timer's.
- `review_shadow.py`: the reviewer's hub verdict against the manager's review, per PR and head sha.
- `builds_shadow.py`: the cards the new dispatcher would start against what the router started.
- `planner_shadow.py`: the cards the new planner would file against what the old one filed.

Ticks (one pass each, do nothing unless the pair's switch reads `shadow`):
- `shadow_tick.py`: the replies tick.
- `review_tick.py`: the review tick.
- `builds_tick.py`: the builds tick.
- `planner_tick.py`: the planner tick.
- `planner_inputs.py`: makes the two inputs of the planner tick, and the daily "invalid" row when they are unset.

Live path after the flip:
- `replies_live.py`: hub reply tasks and the real outbox, which writes only when the switch is `new`.
- `merge_hub.py`: the merger asks the hub for the verdict of the current head sha (fails closed).
- `verdict_mirror.py`: posts the hub verdict to GitHub as the review the guards read.
- `report-tasks.json`: the reporter task definitions.

Install:
- `install-phase5-units.sh`: installs the user units and the env file (no root).
- `install-export-timer.sh`: installs the single events export timer (#2159).
- `install-shadow-timer.sh`: installs the single replies shadow timer (#2150).
- `phase5-shadow.env.template`: the env file copied once, never overwritten.
- `units/`: the systemd user units, a service (one pass) and a timer (when) each:
  - `phase5-shadow-tick.service`, `phase5-shadow-tick.timer`: the replies tick, every 5 min.
  - `phase5-review-tick.service`, `phase5-review-tick.timer`: the review tick, every 5 min.
  - `phase5-builds-tick.service`, `phase5-builds-tick.timer`: the builds tick, every 5 min.
  - `phase5-planner-tick.service`, `phase5-planner-tick.timer`: the planner tick, every 10 min.
  - `phase5-export-events.service`, `phase5-export-events.timer`: the events export, every 5 min.

## How a clean day is measured

`tools/phase5-measure --clean PAIR` prints `clean` or `dirty` with reasons for each 24 h window since cut-over. Clean means: no pain case open over 60 min for the pair's roles, no break-glass tool use, no switch flip, no watchdog restart of a part the pair uses, and the pair's metric inside its target. Three clean days in a row finish the pair; a dirty day resets the count. `tools/phase5-measure --targets` computes the four targets over the last 24 h (nearest-rank p95; under 20 samples it says "too few samples", never a pass).

## How to check it worked

- `tools/shadow-report PAIR` exits 0 when the gate passes.
- `tools/phase5-measure --clean PAIR` exits 0 when the pair is done.
- Shadow rows show in the hub journal as task `shadow-PAIR`.
- Switch back at any time with `tools/cutover PAIR old`.

## First steps

Install the user units and env file (no root):

```
M=modules/phase5
bash $M/install-phase5-units.sh
```

Then edit the env file it prints (`phase5-shadow.env`). Nothing acts until a pair's switch reads `shadow` (`tools/cutover PAIR shadow`). It worked if `systemctl --user list-timers` shows the `phase5-*-tick` timers and `tools/shadow-report PAIR` prints counts.
