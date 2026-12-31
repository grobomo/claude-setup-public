# RCA: Review follow-up cards asked for work a merged PR had made moot (#4674)
<!-- Index: RCA: moot Review follow-up cards || fixed in #4674, part of #1728 -->

Found: 2026-12-31, planner draft dl-42dcd141. Part of #1728.

## Symptom
- 2026-12-30: 9 of 10 held Review follow-up cards (#4107 #4111 #4136 #4140 #4147 #4158 #4170 #4171 #4230) were DONE ALREADY claims the gate refused.
- 2026-12-31: #4593 (PR 4074) asked to fix CI red at f558aad while the merged head fe5f08f was green; #4590 (PR 4078) asked for a fix at 85d4068 while the PR merged at head 3112c3a.

## 5 whys
1. Why did a worker get a card with nothing to do? The card listed a CI failure of an old commit.
2. Why was it listed? The review of a PR reads all its commits, and the reviewer names CI red wherever it saw it.
3. Why did it reach a card? followup_card filed the review's Fixes list through code_fixes, which only dropped "PR body" items.
4. Why not checked against the head? code_fixes had no idea which commit merged.
5. Why did nobody see it? No test used a real review shape with an earlier-commit CI item.

## Options
Reddit: not asked (internal). A: ask the reviewer for merged-head-only text (a prompt change, not enforceable, old reviews stay). B: filter in code_fixes with the merged head (chosen: deterministic, testable). C: fetch live CI of the head (a network call per item; the head is known green because it merged).

## Fix
code_fixes(text, head) drops an item whose first sentence names CI/checks red or failing at a sha that is not the merged head, or edits the PR description (unless it names a repo file). Items about a missing file, real code or CI red at the merged head stay. Test: tests/test_followup_moot_items.sh.
Proof signal: 0 new Review follow-up cards closed DONE ALREADY with no change over 3 days.
