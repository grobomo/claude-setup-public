# 0155: the limiter counts live runs from pid files, and every scenario takes a slot
<!-- Index: 0155: limiter counts slots from pid files; scenarios take a slot (#1786) || accepted -->
Topics: workers testing

Status: accepted, 2026-12-21 (card #1786, step 9 of wiki/plans/rebuild-phase-4.md). Part of #1728.

## Context
The dispatcher ran with an admit-all stub (#1780). The plan wants slots, a
RAM floor, a GitHub rate floor, replies first and a usage wait, with each
failure of a reader marked fail-open or fail-closed. The hub has no list of
live runs, and the harness must take a slot like any run.

## Options
1. Add a hub route that counts live leases. A contract change, and a hub
   outage would hide the count.
2. Count pid files of live processes under the runner state dir
   (`running/` written by the dispatcher, `slots/` written by scenarios).
3. A lock per slot (flock). Safer against pid reuse, but a slot table
   with accounts (claude2 to claude9) is not mapped to locks yet.

## Choice
Option 2. No contract change; a dead process stops counting by itself; the
reader is one small function. Pid reuse can only over-count (a wait, not a
double start). Per-slot account mapping stays in slots.json for Phase 5.

Fail-closed: slots.json missing or unreadable (refuse, and pain when quota
is left). Fail-open: RAM or GitHub rate unreadable (admit and pain), usage
file unreadable (no gate, decision 0072). All numbers in slots.json are
marked "unmeasured" until the Phase 0 measurements exist; a test enforces it.

## Consequences
- Nothing is wired into live settings; Phase 5 installs the dispatcher.
- The GitHub rate reader exists and is tested, but the dispatcher does not
  call `gh` yet (it passes no runner), so fake-gh scenarios stay quiet.
- A scenario waits up to HARNESS_SLOT_WAIT seconds (default 300) for a slot.
