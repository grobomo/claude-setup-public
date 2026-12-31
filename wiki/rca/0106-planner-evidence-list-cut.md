# 0106: the claim gate cut a planner post's numbered Evidence entries
<!-- Index: RCA 0106: planner Evidence list cut || the #4356 plan-line cut also matched "1. path:line" entries under Evidence:, so the part looked empty (#4435, part of #1728) -->

Symptom: a planner post (planner draft 3 on #4435) with a numbered Evidence list ("Evidence:" then "1. path:line" lines) and a result word in a Problem line was refused with "'Evidence:'/'Sources:' part is empty". The entries were present.

Cause chain (5 whys):
1. Why refused? `split()` found the Evidence header but no entries under it.
2. Why no entries? `check()` runs `drop_planner_plan_lines` on the whole text before `split()` (tools/claim_gate.py, #4356).
3. Why did that remove entries? `PLANNER_PLAN_LINE` treats any `\d+\.` line as an item title, and a numbered entry has the same shape.
4. Why the same shape? Item titles and evidence entries are both numbered lists; the regex had no notion of where the Evidence part begins.
5. Why not caught? The #4356 test used only an inline entry ("Evidence: path:line"), never a list under the header.

Fix (#4435): cut plan lines only above the first Evidence/Sources header (the `SECTION` regex `split()` already uses); the header and entries pass unchanged to `split()` and the hook. Rejected: changing the planner to render an inline Evidence form (modules/runner/start-planner-run), which would leave the gate with one rule per list shape.

Test: tests/test_claim_gate_planner_plan_lines.py, numbered-Evidence case; a mutation back to the whole-text cut fails 4 checks (CAUGHT).
