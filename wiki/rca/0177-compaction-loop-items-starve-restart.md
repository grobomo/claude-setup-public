# RCA: 9 auto-compactions in 44 min; the restart ask never reached the sto...
<!-- Index: RCA: 9 auto-compactions in 44 min; the restart ask never reached the sto... || #4744 -->

## Symptom
9 auto-compactions in 44 min; the restart ask never reached the stop hook output

## Timeline
- 2026-12-31 19:09-19:53 CST: 9 auto-compactions in 44 min, preTokens 84-89k.
- 19:54: the user: "the auto compact seems to be almost looping".

## Cause chain (5 whys)
1. Each compaction refilled the context: the stop hook re-injected the ~8000 char secretary items text on every stop.
2. The restart ask (#334, firm_restart_reason) never ran: main() returned from the items branch before reaching it.
3. The idle ask (IDLE_RESTART_TOKENS 100000) sat above the ~85k compaction point, so it never fired either.
4. The compactions counter was one global file, not per session, so it could not be trusted per session.
5. Each design was right alone; nobody checked the order of the branches against the compaction point.

## Why tests missed it
Tests for the restart ask (test_work_hooks.sh 20a-20g) ran with no waiting items. No test combined items and 2 compactions.

## Why nobody noticed sooner (missing alarm?)
The loop looked like normal work. Nothing counted compactions per hour.

## Fix
- firm_restart_reason runs before the items branches.
- Compaction count per session id (compactions.d/SID, written by show-session-facts.sh).
- A repeat stop with the same items prints one short line, not the full text.
- IDLE_RESTART_TOKENS defaults to 60% of CLAUDE_CODE_AUTO_COMPACT_WINDOW.
- tests/test_stop_restart_with_items.sh: a mutation (ask moved back after the items) fails it.

## Prevention
The new test pins the order. Still open: an alarm on compactions per hour (a planner card).
