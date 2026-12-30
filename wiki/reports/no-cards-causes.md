# Why workers sit in no-cards 37 % (#935, part of #913)
<!-- Index: Report: why workers sit in no-cards (#935) -->

Status: PARTIAL. The code-side causes are named below. The
share of time per cause could NOT be measured: see "Data gap".
The "90 % of no-cards time named" goal is not met; fix 1
below makes it measurable.

## What no-cards means (code)

`tools/route-cards-to-workers`, `assign()`: a free worker gets
state `no-cards` when nothing in `pool` passes `may(w, x, p0)`,
or when every card it tried was an adopted PR (#239, #257).
`pool` = Queued + OPEN cards that are:
- not held back (`worker_card.held_back`: label `manager` or
  `blocked`; worker-ok is NOT needed since #830),
- not already in the routes table or freed this tick,
- not a parent of an open sub-card (title "(part of #N)",
  #655).

Then `may()` also drops a card when: P0 is on and the card is
not P0 (#555, shows p0-standby), the card has a sensitive-word
hint and the worker has no exam pass (#408), or its Plan names
a file that a Now card's Plan also names (#877).

## Causes, from the code

Table (38 columns), share = not measured:

```
cause              where it is logged
-----------------  -------------------
A no Queued cards  nothing (no bits)
B label manager    idle_why "manager"
C label blocked    idle_why "blocked"
D parent of open   stdout only; NOT in
  sub-cards          idle_why
E hint, no exam    "hinted" line
F file overlap     "held: overlap"
G P0 standby       state p0-standby
H taken/freed      nothing
I only adopted PR  nothing
J browser card,    "held for W: host
  host RAM small     too small" (#993)
K this-host card,  "#N this-host:
  worker is remote    local only"
                     (#1217)
L remote-host card, "#N remote-host:
  worker is local     remote only"
                     (#3775)
M P0 borrow        why letter M
  refused (flag)     (#4283)
```

Observations (from code, not from data):
- Queued "not shrinking" while workers idle means B, C or D
  hold the cards, or Queued holds cards the board counts but
  the router does not (not OPEN, wrong status field).
- D is invisible in the idle line. A big umbrella card
  (this one's parent #913 is one) sits in Queued, looks
  routable on the board, and is skipped with one stdout line.
- A has no trace at all, so "no Queued worker cards" and "the
  router has a bug" look the same in the history.

## Data gap (why there is no share table)

1. `router-history.jsonl` holds, per beat, only
   `{"time", "workers": {NAME: {"state"}}}`
   (`beat()` in the router, `router_history.worker_states`).
   It does not record the Queued cards or why each was not
   routable. Replaying the router's selection code later is
   not possible: the board at that time is gone, only the
   present board exists.
2. The worker sandbox that wrote this report has no history
   file and no read access to the board repo
   (`tools/read-card` answers 404). Nothing was measured.

So this card's step 1 (per interval, list Queued cards and
the reason) cannot be answered from the past. It needs new
data, going forward.

## Top 3 fixes

Expected gains are unmeasured; none can be given honestly
before fix 1 has run for a day.

1. Record the reason, per beat (small router change). In
   `assign()` the pool filters already run each tick. Add to
   each worker verdict a key `why`: counts per cause A..I and
   the first 3 card numbers each, e.g.
   `{"B": [3, [411, 412, 420]], "D": [1, [913]]}`.
   `router_history.worker_states` ignores unknown keys, so
   old readers keep working. Then a read-only report sums
   no-cards seconds per cause. This is what makes the 90 %
   goal checkable after one day of data.
2. Show D in `idle_why` (one line: "#913 parent of open
   sub-cards"). Cheap and removes the one cause that looks
   like a router fault on the board. Consider a board badge
   on parent cards ("umbrella, not routable").
3. If fix 1 shows B+C dominate, the lever is supply, not the
   router: the manager promotes or unblocks cards faster, or
   the router keeps a minimum of N routable cards in Queued
   (alarm when below N, like the starve alarm #403). If A
   dominates, add cards; no router change helps.

Not proposed: changing `may()` rules (E, F, G). They protect
the exam gate, file collisions and P0; relaxing them trades
safety for utilization with no evidence yet.

## Next step

A card for fix 1 + the report tool (`tools/report-no-cards-
causes`, read-only, same style as `report-card-flow`). Part of
#913. Re-run this report one day after it ships.

Source: `tools/route-cards-to-workers` (assign, idle_why,
open_parents, may, fits, file_overlap, beat),
`tools/worker_card.py`, `tools/report-card-flow`,
`modules/claude/daily-reflection/router_history.py`.

## Update (#939)

Fixes 1 and 2 are built. The router writes `why` into each
no-cards / p0-standby worker row (causes A-H; I, the adopted
PR, shows as H because the card is freed), and `idle_why`
names D. #993 adds cause J: a card that needs the browser
check, held off a host with too little RAM. Read it with `tools/report-no-cards-causes [--hours N]`
(causes overlap: one beat can have several). Re-run this
report one day after the router restarts.
