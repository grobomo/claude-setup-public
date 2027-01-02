# RCA: office watchdog rule:root counted hook-blocked sudo and counted one call twice (#4952)
<!-- Index: RCA: rule:root over-count || fixed in #4952, part of #4321 -->

Found: 2026-12-31, delegate dl-d9171c1a. Part of #4321.

## Symptom
The manager-rules log had 4 rule:root rows in 24 h. The last two quoted one Bash call (made 17:52:32 local), logged at 17:52:17 and 17:57:03. The manager made 3 sudo attempts in 24 h; the PreToolUse hook block-sudo-probes.py denied all 3 and none ran. So 4 of 4 rows were not root use, and the "Manager rule breaks 24h" facts line was inflated.

## 5 whys
1. Why were there 4 rows for 3 denied calls? Denied calls were counted, and one was counted in two passes.
2. Why denied? tool_calls() read tool_use blocks only; the matching tool_result (text "PreToolUse:Bash hook error") was never read.
3. Why twice? rule_gate() took now at pass start, did slow label reads, then read the transcript with no ts <= now bound and saved since=now. A call stamped between now and the read was seen in this pass and, being newer than the saved since, again in the next.
4. Why no test? Fixtures wrote tool_use lines only, all 60 s before now: no result, no call after now.
5. Why not noticed earlier? The count fed a facts line nobody cross-checked against the transcript.

## Choice for (a)
A hook-denied call is dropped, not logged under a new label. The rule is "no sudo without approval"; a refused call broke nothing, and the hook already logs the refusal. A second label would need its own DO/WORDS entries and facts handling for no reader. Denied = tool_result text starting `PreToolUse:<Tool> hook error`.

## Fix
tool_calls(since, until): skips denied ids and lines with ts > until; rule_breaks passes now. A later call is picked up next pass (its ts > the saved since = now). Tests m, n, o in tests/test_office_rule_gate.py; removing either fix fails its test (run-mutation).

## Limit
A call whose result is not yet written at scan time counts as run. Hook denials return at once, so the window is small.

## System that prevents it
Enforced by: tests/test_office_rule_gate.py (tests m, n, o)
Proof signal: rule:root rows in manager-rules.log with no matching allowed sudo call in the transcript, 24 h after merge: 0
Check: python3 -I tests/test_office_rule_gate.py
