# How to cut over the builds pair (#2171)
<!-- Index: Cut over the builds pair || gate check, flip, release held cards, rollback, clean days (part of #1728) -->

Pair 3 (builds and planning): the old router and planner timer give way to the new hub dispatcher and planner. Plan: wiki/plans/rebuild-phase-5.md. Code: modules/cutover/cutover.py, tools/cutover. Every command below ran against a throwaway state dir (`STATE=$(mktemp -d)`), output pasted. Commands marked LIVE need the real hub and are not run in docs.

Who runs it: the manager account that owns the state dir (`$STATE/cutover/builds`). No root is needed, so no sudo plan. If a step ever needs root, add its sudo plan (commands, why, check) before asking.

Setup for the examples (a throwaway dir):

```
T=$(mktemp -d)
export STATE=$T
```

## 1. Before: the gate check

Read the shadow ledger report. Input is the JSON from the hub ledger (LIVE: what `GET /journal?task=shadow-builds` returns).

```
tools/shadow-report builds < FILE
```

Empty input prints (real output):

```
shadow builds: 0 items
  match    0
  ...
gate: FAIL (only 0 of 20 items;
  less than 24 h of shadow)
```

Flip only when it prints `gate: PASS`. Any `unsafe` item blocks the flip. Also run `tools/phase5-measure --targets` (needs the exported events file, LIVE).

## 2. Flip to new

```
tools/cutover get builds
tools/cutover builds new
tools/cutover get builds
```

Real output:

```
old
builds new (spool)
no free slots given: run cutover
  release-pass SLOTS
new
```

`(spool)` means the hub took no journal entry (no socket in the example); the line waits in `cutover/spool.jsonl`. LIVE: set `CUTOVER_HUB_SOCKET` (the hub socket path) and the journal entry goes to the hub. The switch file is written first, so the hub being down never blocks a flip.

## 3. Release held imported cards

Imported cards sit held in the hub until the flip. After `new`, release them as many as there are free worker slots, priority order (P0 first). A card with a running router row or an open PR is skipped.

```
tools/cutover release-pass 3
```

LIVE only: needs the hub and `tools/route-prs --open`. The socket is `CUTOVER_HUB_SOCKET`, else `HUB_SOCKET`, else the default hub socket (same order as the journal entry, #2765). With no hub listening the pass prints `release: nothing released (...)`, then `run cutover release-pass later`, and exits 1.

Or set `CUTOVER_FREE_SLOTS=3` on the flip line to release at once. Rerunning is safe: a released id is recorded in `cutover/builds-released.json` and never released twice.

## 4. What the old parts do after the flip

Both check the switch first and exit 0 without touching a card (real output):

```
$ tools/route-cards-to-workers
cut-over: builds is new,
  route-cards-to-workers does nothing
$ python3 -I refill-backlog.py
cut-over: builds is new,
  the planner does nothing
```

(`refill-backlog.py` is short for `refill-backlog-from-plans.py`, in modules/claude/role-agents/; run with `STATE_DIR=$T`.) Their timers keep firing and exit at once. `claude-wake.timer` also keeps running: it does other jobs (see the retire list). Heartbeat readers of the router (worker-alarm and others) may report a stale router: that is known, see finding 4 of the retire list.

## 5. Switch back (rollback)

At any time, no data is lost:

```
tools/cutover builds old
tools/cutover get builds
tools/cutover rehold-pass
```

Real output:

```
builds old (spool)
old
```

`rehold-pass` (LIVE) holds again every card released earlier and not held now, so the old router does not start a card the hub also runs. It clears the record, so a later `new` releases anew. With no hub listening it prints "rehold: nothing held (...)" and exits 1: run it once the hub is back. Check: `tools/cutover get builds` prints `old`; the old router and planner log runs again within one timer tick.

Break-glass: `BREAK_GLASS=1` lets the old writers act even while `new` (#1835). A use makes that day dirty (step 6).

## 6. Clean days

```
tools/phase5-measure --clean builds
```

Real output with no events (exit 1):

```
builds: no complete day since cut-over
builds: 0 clean in a row, not done
```

Exit 0 and `DONE` mean 3 clean days in a row. A dirty day (a break-glass use, a double start) resets the count. LIVE: needs `tools/phase5-export-events` to write the events file first.

## 7. After 3 clean days: deletion list

Do nothing here. The list, with the order and the PR split, is wiki/plans/retire-list-phase5-pair3.md (step 17). In short: the router and its tests, `route-prs`, `dispatch-queued-cards`, the route-now unit, the planner timer and script. Kept: `route-start`, `route-stop`, `route-act`, `claude-wake.timer`, the merge sweep. Last step: `tools/cutover builds retired`.

## Live-only summary

- gate PASS and the events file: need the hub ledger.
- release-pass, rehold-pass, journal entry: need the hub socket (`CUTOVER_HUB_SOCKET`, else `HUB_SOCKET`).
- clean-days with data: need the exported events.
