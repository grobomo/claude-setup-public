# 0163: A met deadline does not ring the bell (#1917)
<!-- Index: 0163 Met deadline (done -> fire) does not ring the bell || accepted -->
Topics: workers testing

Status: accepted, 2026-12-21. Part of #1728 (Phase 5 wires the bell).

## Context
`tools/deadline done` fires the hub deadline (#1909) so the clock stops reminding it. But `deadline.fired` is a bell event (modules/runner/heartbeat.py), so a met deadline would ring like one that arrived.

## Options
- A. Journal entry before the fire; the heartbeat skips a `deadline.fired` whose id has it. No hub contract change.
- B. New "met" state or route in the hub. Contract change, more code.
- C. Drop done -> fire. The clock would keep reminding a met deadline.

## Choice
A. `deadline_hub` writes journal (task "deadline", type "done", body `{"deadline_id": ID}`) then fires. The event data already carries `deadline_id`, so the heartbeat looks it up in `GET /journal?task=deadline`. Hub unreachable on the lookup: ring (a bell too many beats a missed one).

## Why
Derive first, contract change last (lesson 1762). Journal first, fire second: the bell never sees a fire without its entry. Test: tests/test_bell_met_deadline.sh.
