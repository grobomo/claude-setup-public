# Lesson: a shadow-mode checker needs its own state file for dedupe and the daily cap (#2894)
Topics: testing shell-and-scripts

`tools/master-log-baseline check` raises nothing, so it has no outside place to remember what it flagged. Run every 10 minutes it would repeat the same flag and the "5 level 2 flags a day" cap would never fill. The fix is to read `shadow.jsonl` back: a flag is skipped if the same part, kind, reason and hour is already there, and the cap counts today's level 2 lines there. The cap also must only demote a flag the baseline raised: a line a rule had already put at level 3 keeps level 3 (`max(flag, seen)`), and mutation checks on the cap and on `max` both caught the test.
