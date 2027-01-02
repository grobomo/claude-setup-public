# 0191: the auto reviewer misjudges CI
<!-- Index: RCA: The auto reviewer sent back green PRs: pending CI became a final ve... || #4789 -->

## Symptom
The auto reviewer sent back green PRs: pending CI became a final verdict, an old CI fail was carried to a head where it passes, and a pasted local test run was asked for although CI ran it

## Timeline
- 2026-12-31 16:03 CST: PR 4022 (#1296) got "changes" with the only fix "CI not finished at the PR head: run-local-tests". At 16:20 CST the same head was green. No new verdict came and the fix-run cap (5) hit. Earlier: PR 4073 (#4527), PR 4105 (#4601).
- PR 4071 (head cfe5bc5) was asked to fix "wiki=fail at commit 05ed3b7" while wiki passed at cfe5bc5; PR 4123 (head 59c614f) was asked to fix "run-local-tests=fail at b7ba3dd" while it passed at 59c614f.
- PR 4071 was also asked to paste a tools/run-local-tests result the loaded host could not finish, although CI run-local-tests passed at that head; the fix run pushed nothing and the cap hit.
- 2027-01-01: card #4789 found the three together (refiles dl-14759802; merges dl-3506c597, dl-236c93af, dl-5e5ab8c9).

## Cause chain (5 whys)
Case a, pending CI:
1. Why did PR 4022 sit with "changes"? The verdict row was final and the fix run had nothing to fix.
2. Why final? `ci_results` returned "CI not finished" as a fix line, so the review wrote a "changes" verdict (rc 0); the router treats an rc 0 row as done for that head.
3. Why did the reviewer run with CI pending? The router hands over a PR when its snapshot says "not pending"; CI can start or restart after the snapshot, and the reviewer re-reads CI live.
4. Why was pending treated as a finding? #4369 put CI on the same path as the hash and secret checks, where every result is final for the head. A pending check is a state, not a result.
5. Why no retry? The router has retry only for rc 2 (hourly) and rc 3 (twice), both failures of the tool, never "not yet".

Case b, a stale fail:
1. Why was "wiki=fail at commit 05ed3b7" asked at cfe5bc5? A send-back comment or an earlier review (carried by #4030 / #3117) named it and the model repeated it.
2. Why did the model repeat it? It never saw the check states at the head; the carried text was the only CI evidence it had.
3. Why did nothing drop it afterwards? Every check after the model (`check`, `gate_earlier`) looks at the shape of the text, not at GitHub.
4. Why did carried findings have no time? #4030 keyed them to text and a head, not to "the fact it names is still true".
5. Why no test? The tests gave the model a fake answer and never a GitHub state that contradicts it.

Case c, a pasted local run:
1. Why a paste ask? The rubric's "no test run shown" habit, and the model saw no CI result.
2. Why was it unanswerable? The shared test lock keeps a loaded host from finishing tools/run-local-tests, so the worker could not comply.
3. Why did CI not count? Nothing told the model that the CI job run-local-tests is the same run.
4. Why did the cap hit? A fix run that pushes nothing still counts as a round.
5. Why no test? Same as b: no CI state in the model's input.

## Why tests missed it
tests/test_review_worker_pr*.sh stubbed gh with one fixed CI result per test and the model with one fixed answer. No test changed CI between two runs of the same head, and none gave the model a fix that contradicts GitHub.

## Why nobody noticed sooner (missing alarm?)
A "changes" verdict with a CI fix looks normal. The proof signal (24 h with 0 auto-review files whose fix cites a check that is green or pending at that head, counted from auto-reviews/*.tests.log) is the alarm; this page adds no sensor yet (marker tests/pain/uncovered.d/0191).

## Fix
Case a is already fixed on main by #4798 (RCA 0196): a CI wait exits 2 with a `CI wait:` line and a `.retry` file, and a wait past 60 min raises stuck_pr; tests/test_review_worker_pr_ci_wait.sh pins it. This change adds no second contract (decision [0338](../decisions/0338-review-judges-ci-by-head-state.md)).
Cases b and c: the reviewer reads the check states once at the head (the same gh call as the CI fix line, guarded PRs only) and gives the model a block "CI checks at the PR head" plus one system-prompt rule: no fix about a passing check, no repeat of a fail named for another commit, no ask for a pasted run-local-tests result while the check run-local-tests shows success. Code removes no finding. Pinned by tests/test_review_worker_pr_ci_state.sh.
Known limit: a check name comes from a workflow the PR can edit; a PR that edits one shows it in the diff the model reads, and a red check still forces "changes" in code.

## Prevention
- Done: the tests above (case a by the #4798 test, b and c by the new test).
- Todo: a sensor for the proof signal (a card when an auto-review cites a check that is green at that head); a check list the PR cannot influence (for example the base branch's required checks).
