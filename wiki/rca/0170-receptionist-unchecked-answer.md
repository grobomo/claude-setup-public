# RCA 0170: receptionist answered without checking the rules (#4703)
<!-- Index: RCA 0170 Receptionist unchecked answer || part of #1728 -->
Topics: workers

## Symptom
User correction 2026-12-30 19:27 CST on #4422: the receptionist first reported claude5 fine without checking, then called claude5 on #2085 a break of decision 0188. At that time 0254 (borrow after a wait, 8 min per 0265) allowed it. Two wrong answers in one thread.

## 5 whys
1. Why wrong? It answered from recent.md and issues.md text, with no check of live state or of the rules.
2. Why did it read 0188 as the rule? 0188 had no pointer to 0254, so the newest rule was invisible from the old record.
3. Why no pointer? Nothing asks a record that changes another's rule to say so, or the older record to link back.
4. Why not caught? No lint for amend back-links, and no test runs receptionist answers against rule cases.
5. Why did the system allow it? Decisions link forward (Supersedes) by habit only; a partial change ("amends") had no convention at all.

## Fix
- This PR: `Amends: NNNN` convention plus tools/check-decision-amends (the older Index NOTE must say "amended by NNNN"), backfill 0188/0254/0265, tests/test_decision_amends.sh.
- Follow-up PR (split, see #4703): tools/check-receptionist-oddities (live oddities list before each reply), the rule in wiki/howto/receptionist-rules.md, its decision record and test.

Note: 0314 (#4453) later ended borrowing, so the #2085 case is history; the link gap it exposed is general.
