# RCA: the claim gate refusal hides the passing form (#4650)
<!-- Index: RCA: claim gate refusal hides the passing form (#4650) || dl-439bf914 -->

Symptom: the #4282 post took 10 refusals to pass; the #2135 flag answer took 1.

Causes, each confirmed in tools/claim_gate.py before the fix:
1. The refusal hint listed entry kinds only (URL, sha, path:line). It never showed the shape that passes, a quoted line plus "(evidence N)" (lesson 3944).
2. The check-claims reason was cut at 500 chars in one block, so later reasons were dropped or cut mid-word.
3. Nothing counted refusals per passed post, so the cost was invisible.

Why nothing caught it: no test read the refusal text.

Fix: the refusal prints a short passing example, every reason on its own line (each cut on a word edge), a hint for "unclear" naming tools/keep-output, and the log writes "passed" with after_refusals per poster and target. The target comes from env CLAIM_GATE_TARGET until the target field of dl-2555282d lands.
