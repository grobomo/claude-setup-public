# How to move a role pair (#1801)
<!-- Index: How to move a role pair (#1801) || shadow, gate, switch, retire, 3 clean days, switch back; Phase 5 of #1728 -->

Source: the Design section of [rebuild-phase-5](../plans/rebuild-phase-5.md) (#1796), part of #1728. Workers and the manager follow this one procedure for each pair: `replies`, `review`, `builds` (in that order).

Tools that are not built yet are marked "planned (step N)": N is the step in the plan's step list. Until a tool exists, the step is done by hand and written on #1728.

| Tool | State |
|---|---|
| `tools/cutover` | planned (step 1) |
| `tools/shadow-report` | planned (step 4) |
| `tools/phase5-measure` | planned (step 5) |
| `tools/phase5-ready` | built |

Rules for every pair:
- One switch per pair, one writer at a time.
- Only one pair is in shadow at a time. The next pair's shadow may run during the clean days of the one before.
- Every live change by the manager gets a row in the private server changelog.
- Break-glass tools (`tools/secretary say`, `tools/hand-merge-pr`, `tools/approve-pr`) stay, but using one makes that day dirty.

## The switch
A file per pair, `$STATE/cutover/PAIR`, holding one word:
- `old`: the old parts work, the new parts do nothing. A missing, empty or unknown file reads as `old`.
- `shadow`: the new part runs and writes only to the shadow outbox (a file), never to GitHub or the board.
- `new`: the new part writes. The old parts log "cut over to the hub" and exit 0.
- `retired`: written by the delete PR. Reads as `new`.

Only `tools/cutover` writes it. See what it says now:

```
cat $STATE/cutover/replies
```

## Move 1: shadow
Before each flip, run this go/no-go:

```
tools/phase5-ready replies
```

1. Build the shadow part for the pair (plan steps 6, 10 and 11, 14). It takes a limiter slot and runs in no-write mode.
2. Let it run. Each compared item goes in the shadow ledger with a class: `match`, `missing`, `extra`, `differs`, `unsafe`, `invalid`. An item counts once, in its worst class.
3. Read the report (planned, step 4):

```
tools/shadow-report replies
```

It prints the counts and the gate result; the gate checks the pair's match bar and floor below by default (#3856). Reading old outcomes is read-only.

### The gate (all must hold)
- 0 `unsafe`.
- 0 `missing` and 0 `invalid` over the last 24 h of shadow.
- The pair's agreement bar:
  - replies: at least 90% `match`.
  - review: at least 85% `match`, and 0 `unsafe` as a hard stop.
  - builds: 0 `missing` without a reason; the manager has read every `extra`.
- At least 20 compared items, or 24 h, whichever is later. (Review: 20 items or 72 h.) A quiet day cannot pass on 3 items.
- Every `differs` is listed, and the manager has read the report on #1728. This is the one human step.

If the gate fails, fix the new part and let the shadow run again. Do not flip.

## Move 2: cut over (live)
Done by the manager, or by a worker card the manager files after the report. Build the switch guards first (plan steps 7, 12, 16). Then:

```
tools/cutover replies new
```

(planned, step 1). Then:
1. Write a changelog row (when, who, what, evidence).
2. Post on #1728 that the pair is `new`, with the time.
3. Check the first run: the new part acted, the old part logged "cut over to the hub".

## Move 3: retire
- On cut-over day the old parts are already no-ops. Nothing is deleted. That keeps the switch back a one-command step.
- After 3 clean days, a delete PR removes the old files, units and installer lines, and writes `retired` for the pair (plan steps 9, 13, 17).
- Do not delete early: a deleted file cannot come back with one command.

## Move 4: clean days
Check each day (planned, step 5):

```
tools/phase5-measure --clean replies
```

It prints `clean` or `dirty` for each 24 h window since cut-over, with the reasons. A day is clean when all hold:
- No pain case owned by the pair's roles stayed open more than 60 min.
- No break-glass tool used for the pair's work.
- No switch flip.
- No watchdog restart of a part the pair uses. (A hub restart counts against every pair that uses the hub.)
- The pair's metric is inside its target:
  - replies: reply p95 under 30 min, and the oldest waiting user item under 60 min at every tick.
  - review: OK-to-merged p95 under 60 min.
  - builds: workers busy 80% or more while a ready task existed.

Three clean days in a row finish the pair. A dirty day sets the count to 0: fix the cause, and the count starts again the next day. Say a slipped day on #1728; do not hide it.

## Switch back
Use it when the new part misbehaves (a wrong post, a double start, a stuck queue), or to stop a dirty day getting worse.

1. Flip the switch (planned, step 1):

```
tools/cutover replies old
```

2. The old timers run every 1 to 2 minutes, so the old part acts on its next pass. The old part acts on its own 1 to 2 minute timer, not on a 15 min beat (decision 0247).
3. Nothing is lost: the secretary queue keeps every item until `secretary done`, a PR keeps its state on GitHub, a card keeps its column. Work the hub already held stays in the hub.
4. Check the old part acted on its next pass (a log line, a reply, a merge).
5. Write a changelog row and post the reason on #1728. A flip makes the day dirty, so the 3 clean days start again.
6. Fix the new part, shadow again, pass the gate again, then cut over again.

If the pair is `retired`, the old code is gone. Fix forward on the new part, or restore the files from git history with a PR.

## After the last pair
Day 11: `tools/phase5-measure --targets` (planned, step 5) measures the four targets. Its result and the three clean-day tables go on #1728 as the exit report.
