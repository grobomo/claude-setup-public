# RCA 0083: check-claims gave different verdicts for the same draft
<!-- Index: RCA 0083: check-claims verdict flip || the same draft got REFUSED, REFUSED, PASS in 3 runs; decision 0285 had measured only fixed claims (#4252, #1728) -->
Topics: testing wiki-and-docs

## Symptom
The same draft B got REFUSED, REFUSED, PASS in 3 runs (2026-12-29); draft A passed once and was refused 3 times later. Decision 0285 had found 0 flips in 15 runs.

## 5 whys
1. Why did the verdict change? The per-claim judge (`judge()` in tools/check-claims) was given a different input or answered differently on the same input.
2. Why a different input? The judged text was the `claim` field that the LIST step writes anew on every run (the model rewords it). Only the quote is checked against the reply. So the same reply reached the judge as a differently worded claim each run, and the yes-cache (keyed by claim text) missed too.
3. Why a different answer on the same input? One verdict call at model temperature: a borderline claim can answer yes once and no the next.
4. Why did 0285 miss it? It replayed 3 saved replies with the LIST output held fixed (a saved claim), so the LIST wording never varied; and a clear yes or clear no is stable. The flip needs a borderline reply plus a re-listed claim.
5. Why did nothing catch it? No test fed LIST output that changes between runs.

## What was measured, and what was not
The worker has no model access, so LIST output across runs on the real drafts was NOT measured here; draft A and B are not in the repo. Causes 2 and 3 are shown by code reading and by a fake model that rewords the claim each run (tests/test_check_claims_flip_draft.sh): before the fix the verdict alternated (exit 1 0 1 0 1); after it, 0 0 0 0 0. The manager can confirm on the real drafts with a logged-in model by running the checker 5 times (reply file as argument).

## Fix
See decision 0289 (supersedes 0285): the judge sees the reply's own line (fixed by code), one call per line, and a majority of up to 3 verdict calls.
