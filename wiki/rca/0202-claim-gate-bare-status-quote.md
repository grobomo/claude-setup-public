# RCA: claim gate refused a bare quote of a kept line "MERGED" (#4828)
<!-- Index: RCA: claim gate bare status quote || short whole-line quotes and "PR N is merged" now pass in code; part of #1728 -->

Part of #1728. Card #4828 (planner draft dl-137a2e17).

## Symptom
- claim-gate.log (manager host), 2026-12-31: 3 answer-flag refusals. 23:42: quote `MERGED` refused `evidence says no: "MERGED" Status is MERGED` though the cited kept file has a line exactly `MERGED`. 22:13: `PR 4221 is merged` refused `evidence not found: MERGED (MERGED)`.
- The worker could not read the manager host log, so the test rebuilds both posts from the card text (kept file `$ gh pr view 4221 --json state -q .state`, `MERGED`, `exit: 0`).

## 5 whys
1. Why refused? The line went to the model judge, which saw the extractor's restatement ("Status is MERGED") plus a 3-line file and answered no.
2. Why the judge at all? tools/check-claims `whole_line_copy` passes a whole-line copy in code only at 10+ chars (MIN_WHOLE, #2468); `MERGED` is 6. `PURE_QUOTE` also needs 10+ chars.
3. Why 10? The limit stops a short unquoted fragment ("not done") matching a short evidence line by chance. A line that is only a quote of one whole evidence line cannot drop a "not" (lesson 1617): it says no more than the file.
4. Why did "PR N is merged" fail? It is not a quote at all, so only the judge (or, when the model fails, the structural pass) could pass it; no code rule knew a kept `gh pr view N` output. The 22:13 entry `MERGED` came from the Evidence: line parse; without the post the exact line is unknown.
5. Why did nothing catch it? Tests had only 10+ char quotes (tests/test_check_claims_verbatim.sh); no test used a one-word status line, the common form of a `gh ... -q .state` kept output.

## Fix
- `whole_line_copy`: a reply line that is only a quote of one whole evidence line needs 2+ chars (MIN_QUOTED); unquoted copies keep 10.
- `prepass`: a line that is only `PR N is merged` passes in code when its entry (tagged, or any entry) is a kept output whose `$ CMD` line names N, with a whole line `MERGED` and `exit: 0`. Anything else still goes to the judge.

## System that prevents it
Enforced by: tests/test_claim_gate_bare_status_quote.sh (both posts pass with a judge stub that always says no; absent quote, other PR number and exit 1 still refuse)
Proof signal: claim-gate.log refusals whose quote is a whole line of the cited kept file per week: 0
Check: bash tests/test_claim_gate_bare_status_quote.sh

## Pain files
0202 has a catalog row (modules/pain/rcas.d/0202.json), its generated scenario and an empty tests/pain/uncovered.d/0202. All three are expected: no sensor emits 0202 yet, so tests/pain/test_sensor_coverage.py requires the uncovered file (same as 0198, 0199).
