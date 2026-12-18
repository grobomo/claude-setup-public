# Plan: fresh session before going idle (#78 step 4)
<!-- Index: Fresh session before idle (#78 step 4) || built -->

Status: done 2026-12-08 (built 21:08 CST; tests 67/67; IDLE_RESTART_TOKENS in keep-working-on-stop.py).

## Problem
Every wake-up types a line into the idle session, so
each wake re-reads that session's whole context.
Measured 2026-12-08 (transcript `usage` of the last
API call): fresh session ~50k tokens; long sessions
idle at 185k-380k. 12-08 had 84 hand-overs at 669k each.

## Options
- A: wake script restarts the session instead of
  typing. Needs a handoff it cannot write itself.
- B: Stop hook, on a WAITING stop with a big context,
  blocks once: "write the handoff, then run
  restart-claude-work.sh". The fresh session handles
  the queue, then idles small. Later wakes are cheap.
- C: restart on every idle stop. Wasteful when the
  context is already small (a fresh start is ~50k).

## Choice: B
Reuses the existing restart path (handoff check,
lock, session state). Threshold
`IDLE_RESTART_TOKENS` (default 100000): about 2x a
fresh start, so a restart only happens when it pays.
Context size = input + cache read + cache creation
tokens of the last assistant message in the
transcript (`transcript_path` from the hook input).

## Test
- Unit: hook blocks on WAITING + big transcript;
  allows on WAITING + small transcript.
- Live: next idle stop logs the context size; k/hand
  on the usage page drops over 1-2 days.
