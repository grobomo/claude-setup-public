# RCA 0070: pre-push skips the RCA suites
<!-- Index: RCA 0070: pre-push skips the RCA suites || a new wiki/rca file with no pain rows went red in CI (dl-5c39b15c, #4191, #1728) -->

## Symptom
CI went red on tests/pain/test_catalog.py and tests/pain/test_rca_cases.py after a PR added a wiki/rca page with no pain rows. PR 3738 and PR 3754 used their whole fix cap (2 runs each), PR 3756 one run.

## 5 whys
1. Why red? The new RCA page had no row in modules/pain/catalog.json, tests/pain/rca-signals.json or the OWNERS table.
2. Why not seen before the push? The pre-push hook did not run the two suites that check this.
3. Why not? The hook runs `run-local-tests --pre-push`: only static checks and suites tagged `# local-only` (#2228, decision 0178). The wiki/rca/ lines of pain-catalog-1763.conf and pain-test-rca-cases.conf had no tag, so both waited for CI.
4. Why untagged? The tag was added by hand for slow suites; these take 175 ms and 2.7 s but nobody looked at the speed of the ones left out.
5. Why not caught since? No check flags a fast suite left to CI that keeps failing.

## Options
- (a) Tag the two wiki/rca/ lines `# local-only`, and test with a scratch repo that `--pre-push` fails for a new RCA without rows (chosen).
- (b) A generic check that lists untagged suites under N seconds from the timing log: wider, needs timing data in CI; a follow-up card.
- (c) Make the author checklist longer: no, a hook is cheaper than memory.

## Choice
(a). tests/test_pre_push_new_rca.sh reads the real conf lines, so removing a tag turns it red.

## Limits
Only the two suites are fixed. Other fast suites left to CI are not found; (b) would.
