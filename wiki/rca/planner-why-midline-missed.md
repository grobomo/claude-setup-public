# RCA: a mid-line "Why: planner draft KEY" was missed by all three parsers (#4768)
<!-- Index: RCA: mid-line planner Why missed || fixed in #4768, part of #4031 -->

Found: 2027-01-01, planner draft dl-568bc96f. Part of #4031 and #1728.

## Symptom
From card #4768 (evidence the router read): dl-08e79dff was filed on #4257 (created 2026-12-30T10:55:28Z), then again on #4270 and #4271 (12:11:22Z). The #4257 body is one line; the Why text sits mid-line ("... fails it. Why: planner draft dl-08e79dff. Undo: revert the PR."). The feed regex matched 0 times, board plan_key_title matched 0 times. 54 issues hold a Why text the line-start regex misses.

## 5 whys
1. Why filed again? The feed saw no card for the key once the 3600 s hold ran out.
2. Why no card? The key was in neither the title (board add found no own-line Why) nor a Why line the feed could read.
3. Why not read? All three parsers (feed WHY_RE, router WHY_KEY_RX, board plan_key_title) were anchored at line start (`^`), each its own copy.
4. Why anchored? The split prompt asks to "end its body with" the Why line, and the #3472/#4031 tests used only own-line fixtures, so a body wrapped as one line was never tried.
5. Why did nothing catch it? Three copies of one pattern drifted apart (board was also case- and end-anchored) and no test fed any of them a real card body.

## Fix (#4768)
One parser, tools/planner_why.py, with no line-start anchor (only no word character or "-" before "Why:"), used at all three sites (lesson 2513). tests/test_planner_why_midline.py feeds the real #4257 line to each site; the old anchor as a mutant fails it.

## Left open
- Fixed here too (review): the feed re-reads each empty why-cache entry once with the shared parser (cache field `_v2` lists the empties already re-read), so the 54 old issues are found.
- board add could also move a mid-line Why onto its own line; with the shared parser this is cosmetic.
