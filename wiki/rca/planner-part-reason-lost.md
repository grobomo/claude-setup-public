# RCA: a planner tick refused in parts kept only the last part's reason (#4758)
<!-- Index: RCA: planner part reason lost || fixed in #4758, part of #4250 -->

Found: 2026-12-31, planner draft dl-19b03b81. Part of #4250.

## Symptom
The planner tick at 2026-12-30 04:38 CST ended "refused" with "part of 1 not posted; part of 1 not posted; every part refused: ... 20 claims, the limit is 15: split the reply" (card #4758). Both items were #1199 sub-cards, so a 19 min draft posted nothing. In 24 h: 25 ticks posted, 32 refused (card text, not re-checked here).

## Cause chain (5 whys)
1. Why nothing posted? Each one-item part was over the 15-claim limit, and post_parts only split while len(items) > 1.
2. Why no fallback for one item? The split (#4250) assumed the limit is a whole-post problem; one heavy item was not in its tests.
3. Already fixed: #4263 (merged 2026-12-30 05:35 CST, 1 h after the symptom) trims unquoted sentences of a one-item part and retries. So the shortening the card asks for is on main; tests (d) and (e) of tests/test_planner_partial_post.sh prove it.
4. Why could nobody tell which part failed for what? The skip line said only "part of N not posted", and the tick row appends `err.strip()[-200:]` of the first whole-post refusal only.
5. Why did the system allow it? No test read the row for a multi-part refusal.

A side finding: the test's mutation checks had failed since #4481 (quote check reads origin/main, which a run-mutation copy does not have), so "mutation caught" lines were silently FAIL in the pre-push run of that file.

## Fix (#4758)
- Each skipped part adds "part KEYS not posted: LAST GATE LINE" to the row; "cannot fit" adds its last gate line too.
- Test (f): two parts refused for different reasons; the row names both keys and both reasons. Mutation removing the reason is caught.
- The test gives a mutation copy a one-file origin/main (git plumbing), so the 4 mutation checks run again.

Not done: capping claims per item in the planner brief. The trim already covers it; a cap is a prompt change best judged with live tick data.
