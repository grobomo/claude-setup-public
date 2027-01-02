# RCA: the manager did chores by hand and asked the user after the 12:36 rule
<!-- Index: RCA: manager did chores by hand, asked the user after the rule || #4347, #4782 -->
Topics: workers wiki-and-docs
Correction: 2026-12-30 13:34 CST
Prevents: dl-7646600c

Found: 2026-12-30 13:34 CST, by the user, direct chat. Part of #1728 and #4347. Written from planner draft dl-7646600c.

## Symptom
After the 12:36 CST rule (chores go to workers, the manager does not do them by hand), the manager still did chores by hand and asked the user about them. User, direct chat 13:34 CST, verbatim: "what kind of system will prevent you from making similar mistakes in the future?" and at 13:36 CST: "ask yourself that question every time you make a mistake".

## Timeline
12:36 the rule was given. Afterwards the manager did chores by hand and asked the user. 13:34 the user asked what system would prevent a repeat. 13:36 the user asked for that question after every mistake.

## Cause chain (5 whys)
1. The manager did a chore by hand. Why: the rule lived in chat and notes, not in a gate at the moment of the choice.
2. Why no gate: RCA pages ended in "Prevention" lists of intentions ("be careful", "remember"), which nothing checks.
3. Why nobody saw it: no page had to say which mechanism enforces the prevention or how to see it work.
4. Why: the RCA template had no field for a system and a measurable signal.
5. Why: an RCA was judged by its prose, not by whether a repeat became impossible or visible.

## Why tests missed it
No test read RCA pages. `tools/delegate` only checked that the named file exists.

## Why nobody noticed sooner (missing alarm?)
A page with a vague prevention looked complete. No count of pages without an enforced prevention existed.

## Fix
New part in every RCA page, "System that prevents it", with `Enforced by:` (repo path or dl- key) and `Proof signal:` (metric plus target). `tools/check-rca-system` (tools/rca_system.py) lints every page from number 0193 on; `tools/delegate` refuses "RCA: wiki/rca/X" when X lacks the part; the pre-push hook runs the lint when a push touches wiki/rca. Pinned by tests/test_rca_system.sh. Older pages are not checked.

## System that prevents it
Enforced by: tools/check-rca-system (pre-push hook and the delegate RCA gate in tools/delegate, dl-7646600c)
Proof signal: wiki/rca pages from 0193 on without the part, lint count: 0 on main
Check: manual no command measures this signal yet, a person reads it

## Prevention
- Done: the lint, the gate, the hook step, the template and README text (this PR).
- Needs the manager: add `bash tools/check-rca-system` to the wiki CI workflow (see the PR body; a worker cannot push workflow files).
