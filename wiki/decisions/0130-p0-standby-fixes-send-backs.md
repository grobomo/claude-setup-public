# 0130: a worker in p0-standby also runs its send-back fixes
<!-- Index: 0130 A worker in p0-standby also runs its send-back fixes -->
Topics: workers

Status: accepted, 2026-12-19 (card #1524, manager decision for #1420). It extends [0126](0126-p0-standby-rebases.md); it does not edit it.

## Context
#1507 added the "standby-fix" log line, but a sent-back ("changes") PR was still held by the p0_held branch. Live log: workers claude5 and claude6 sat in p0-standby at 0% busy for hours while their send-back fixes waited.

## Options
1. Keep conflict rebases only (0126).
2. Also run send-back fixes.
3. Run all fixes, including red CI.

## Choice
Option 2. A send-back is bounded by the review notes; red-CI fixes may be open-ended and stay held. Rules:
- A startable P0 card always wins.
- One standby fix run per worker.
- The usual fix gates (busy, room, limits, STOP, caps) apply.
- A PR with a send-back and red checks stays held.
- Log line: "fix run under P0: worker in p0-standby, send-back fix (#1524)".

## Consequences
- Tests: tests/test_route_p0_standby_rebase.sh (P4-P6).
