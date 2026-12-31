# 0046: check-claims judged a true verbatim quote against the wrong evidence entry
<!-- Index: RCA 0046: check-claims refuses true quotes (model picks the entry, "(evidence N)" unused); claim-gate counts a Plan: spec as a result || fixed by mapping the tag in code, Plan: exempt -->

Found: #4084 (part of #1728), from the #3765 reply draft. Evidence below is from the card text and the code in tools/check-claims and tools/claim_gate.py.

## Symptom
A reply line tagged `(evidence 4)` was refused: the claim was judged against entry 7. Verdicts for the same reply flipped between tries. Separately, a `Plan:` spec comment ("fixed", "Done when") was asked for Evidence: it states what will be built, not a result.

## Cause chain
1. Why was a true quote refused? The second model call got entry 7, which does not hold the quote, and answered "no".
2. Why entry 7? The first model call (the extractor) chose the entry per claim. It copies one from the Evidence list and may pick a neighbour; the reply's own `(evidence N)` tag was read only by the pure-quote prepass (#2252), which skips any line that is not only a quote plus tag.
3. Why did the verdict flip between tries? Whether the extractor picked the right entry varied from run to run, and a "no" is never cached (a "yes" is). So the same reply was sometimes allowed and sometimes refused.
4. Why did the verbatim pass not save it? It ran on the entry the model named, so the right entry was never searched.
5. Why was a Plan: spec asked for evidence? TRIGGERS is a word list (fixed, done, works ...); only a How to test block (#1646) was exempt.

## Why no test caught it
Every test faked an extractor that named the right entry. No test had the model name a different entry than the tag, and none fed a Plan: spec to claim-gate.

## Fix
- check-claims: for each claim, the `(evidence N)` tag on the reply line holding its quote picks entry N in code; the model's pick is ignored. The verbatim pass and the verdict call then see only that pair. Two different tags on a quote's lines refuse; a tag with no such entry keeps the model's pick (old behaviour, so replies with a tag but no list still work).
- claim_gate: a `Plan:` or `## Plan` spec (to the next `## `) is dropped before TRIGGERS, like How to test. Listed Evidence entries are still checked.
- tests/test_check_claims_evidence_tag.sh covers both wrong-entry cases, the tag winning, and the Plan: exemption; three mutations each fail it.

## Measured: verdict instability (#4115)
The verdict call was run 5 times on each of 3 saved replies (a verbatim quote, a paraphrase, a labelled opinion), one claim each, live model, a fresh state dir per run so the yes-cache was off. The manager ran the measure script from the worker's earlier flag on #4115 (the worker has no logged-in model) and copied the output back to the card.

| Reply | Run 1 | Run 2 | Run 3 | Run 4 | Run 5 | Count |
|---|---|---|---|---|---|---|
| verbatim quote | yes | yes | yes | yes | yes | yes 5 |
| paraphrase | yes | yes | yes | yes | yes | yes 5 |
| labelled opinion | no | no | no | no | no | no 5 |

0 flips in 15 calls, no "unclear". With the tag mapped in code (#4084) the verdict call gives the same answer each time on these three. No fix needed: neither majority-of-3 (3x cost on the slow path) nor a yes-cache keyed by entry file hash is added; see decision 0285. Limit: 15 calls is a small sample; a flip rate under about 1 in 5 per claim could still hide. If a flip is seen later, reopen with that reply as the first test case.

## Follow-up: two tags on one line (#4114)
Found live on 2026-12-29: an approve-pr CI quote was checked against entry 1 and refused. Cause: `tagged_entry()` used `PRE_TAG.search(line)`, which returns the first tag on the line, not the tag after the quote. On `A is "x1" (evidence 1). B is "y2" (evidence 2).` the quote "y2" mapped to 1. Why no test caught it: every test reply had one tag per line. Fix: on a line with several tags, the tag right after the quote counts (the text between the previous tag and it holds the quote); no tag after it is refused as ambiguous. One-tag lines keep the old behaviour. Tests: four new checks in tests/test_check_claims_evidence_tag.sh; a mutation back to first-tag-only fails them.

## Follow-up: result words inside a Plan block (#4124)
Gap: the #4084 Plan: exemption dropped the whole block, so "Plan: x. The bug is fixed." or a bare "Plan:" followed by "Fixed it. All 40 tests pass." was never checked.
Why it shipped: the exemption was written to stop false refusals of real Plan comments ("fixed", "Done when"), and the gap was only noted in a code comment ("Known gap"). Why no test caught it: every Plan test put the result in a separate paragraph or section, none put one inside the block.
Fix: tools/claim_gate.py plan_residue() keeps the block bounds but returns the sentences with an unguarded result word. Done when/Test(s)/Acceptance lines, quoted text and digit counts stay hidden. Three new refusal cases plus a real start-planner-run render() and the real Done when line (allowed) are in tests/test_check_claims_evidence_tag.sh; the old whole-block sub fails them.
Limits: the modal rule is a heuristic ("will be fixed" passes, "it is fixed, will retest" is refused). Not measured: the count of newest #1728 Plan comments under old and new rule (the worker token cannot read the board repo).

## Follow-up: says quotes decided in code (#4133)
Gap: a true PATH:LINE says: "TEXT" quote still took a verdict call that could refuse it. Fix: says_ok() in tools/check-claims (decision 0286). Test case: the "two says spans" cases in tests/test_check_claims_verbatim.sh; run-mutation removing the check fails them.

## Follow-up: the model hook got the raw post (#4462)
Gap: check() in tools/claim_gate.py stripped comments, How to test and Plan before the rule checks, but wrote the raw post to the hook file, so the model hook could judge test steps ("it works") as claims.
1. Why did the hook get other text than the rule checks? The strips were added (#1646, #4084) to a local `body` variable; the hook write kept using `text`.
2. Why was that not seen? The hook is a separate script; the strips and the hook call sit in one function but nobody compared their inputs.
3. Why no test? Every hook test checked the verdict, none looked at the file the hook received.
4. Why not? The tests used a fake hook that only exits 0 or 1.
5. Why? The hook point (B10b) was tested as "is it called", not "with what".
Fix: the hook file is the stripped body plus the Evidence/Sources part as split() returns it (the strips never run on the raw post, so an Evidence part after the steps stays). Tests: tests/test_claim_gate_hook_input.sh (fake hook saves its input); a mutation writing the raw text fails it.
