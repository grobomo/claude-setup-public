# 0009: compaction ate the restart handoff
<!-- Index: RCA 0009: compaction ate the restart handoff -->

Found: 2026-12-11 06:46 CST, by me: the
planned restart refused ("write handoff.md
first") right after I wrote it.

## Symptom
restart-claude-work.sh found no handoff;
it had been renamed handoff.md.done-*
seconds after I wrote it. No restart.

## Cause chain (5 whys)
1. Why renamed? show-session-facts.sh
   shows a handoff once, then archives it.
2. Why did it run mid-session? It is the
   SessionStart hook with no matcher, and
   SessionStart also fires on context
   compaction (source "compact"; seen as
   "SessionStart:compact hook success").
3. Why not guarded? The script already
   read "source" for the compaction
   counter (#37), but the handoff block
   never checked it.
4. Why not seen before? Most restarts
   happen with no compaction in between;
   this one landed right on it.

## Fix
- Handoff block skipped when source is
  compact (shown at the next startup).
- Tests 15b (compaction keeps it, not
  shown) and 15c (startup shows it, then
  archives) in test_work_hooks.sh.

## Prevention
- Mutant (guard removed): 15b, 15c fail.
- Lesson "SessionStart fires on compact".
- Source: https://code.claude.com/docs/en/hooks
  (SessionStart matchers: startup, resume,
  clear, compact, fork; read 2026-12-11).
