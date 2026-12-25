# 0218: Phase 5 export maps facts that exist, units post nothing new
<!-- Index: 0218 Phase 5 export maps cutover flips and hub events to measure types (#3034) || accepted -->
Topics: testing

Status: accepted (2026-12-25, #3034, part of #1728)

## Context
phase5-measure reads measure events (switch_flip, task_ready, ...). The exporter kept only journal entries of task "phase5-events". A cutover flip is journaled as task "cutover:PAIR" type "cutover", so clean_days() found no flip and no day. The hub already logs task, lease and case events that no writer turned into measure events.

## Options
1. Map the existing facts in the exporter (journal cutover entries, paged hub GET /events).
2. Each unit posts its own "phase5-events" entry when it acts.

## Choice
Option 1.

## Why
- The facts already exist and are written by the code that owns them; option 2 adds a second write at every site, which can drift or be forgotten.
- The export is rebuilt and merged, so a wrong map is fixed by a code change and a rerun, with no history to repair.
- Gaps stay visible: `verdict_ok` (the hub verdict event holds only verdict_id), `merged`, `break_glass`, `watchdog_restart` have no source. A test fails when the list in the code, the README and the mapping disagree. `pain_open` has no owner (the hub event lacks it), and a lease slot is the claiming agent; `lease.expired` is mapped only when its claim is in the same read.
- Option 2 stays open for the unsourced types.

Consequences: a hub that later adds fields (pr, verdict, owner) allows mapping the gaps; update UNSOURCED and the README in the same change.
