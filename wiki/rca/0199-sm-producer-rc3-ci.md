# RCA: sm producer test failed rc 3 in CI on PR 4236 (#4816)
<!-- Index: RCA: sm producer rc 3 in CI || PR-side stale test, main passes; part of #1728 -->

Part of #1728. Card #4816 (planner draft dl-3ad18969). Finding also goes on #4746.

## Symptom
- CI run 53091557376 (PR for #4746, head c140be7565): `sm default: rc 3` and `sm empty: rc 3` in tests/test_pain_producers_default_sources.sh.
- rc 3 is the "no source" exit of modules/pain/producers/state-mismatch: the env var is unset and tools/TOOL is missing.
- The same test passes on main and in a clean env (`env -i`, no PAIN_* vars). PRs 4238 and 4225 now show run-local-tests pass, so it is not a runner fault.

## 5 whys
1. Why rc 3? The producer's default for PAIN_BOARD_CMD is tools/cards-json-cached (#4746), but the test's fake tree still held `tools/board`, so the file was missing.
2. Why the mismatch? At that head the test (fake `board`) and the producer (default `cards-json-cached`) disagreed: the PR changed the producer default and a merge of main brought the older test line, or the reverse. The diff c140be7565 vs main is exactly that fake line and the missing-tool loop.
3. Why not caught earlier? Each side passed alone; only the merged tree fails (a semantic conflict, no text conflict).
4. Why did the PR merge main without a re-run? CI runs on the PR head, and a later merge commit re-ran it red: the red was the correct signal.

## Verdict
PR-side and already resolved: #4236 merged with the test fixed (fake `cards-json-cached`). No main-side code change needed. Main test run in a clean env: PASS (14 ok lines).

## Prevention
A default-tool change in a producer must change the test's fake tree in the same commit. The test already checks each default tool is missing -> exit 3, so it catches this; no new check needed.

## System that prevents it
Enforced by: tests/test_pain_producers_default_sources.sh (fails when a default tool is missing from the fake tree) and run-local-tests on the merged tree
Proof signal: sm default-source test failures on main per week: 0
Check: bash tests/test_pain_producers_default_sources.sh
