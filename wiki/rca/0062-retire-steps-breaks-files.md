# 0062: the retire-steps PR broke run-local-tests, removed a used test and retired an unfinished job
<!-- Index: RCA 0062: retire steps breaks files (allow-list line left, used pin test deleted, detached job not waited for) || retire PR 3726 went red (#4145, part of #1728) -->

Found: 2026-12-29, planner draft dl-92716947. Part of #1728.

## Symptom
PR 3726 (approval-queue's automatic "retire applied gsu steps" PR for #3998 and #3512) is red: run-local-tests says `FAIL allow-list: test_queue_3512_steps.sh is gone: drop the line`. The same PR deletes tests/test_queue_3512_steps.sh, which tools/repin-queue-steps uses as its default pin test (REPIN_PIN_TEST), and it retires wiki/queue/3998.steps although the detached updates job that step 5 started had aborted (dl-b3aec77b). Three wrong outcomes in one PR.

## Cause chain (5 whys)
1. Why red? retire_tests deleted the test but left its line in tests/hermetic-header-allowlist.txt, and run-local-tests refuses a line for a gone file.
2. Why left? retire_tests (#2214) was written before the allow-list existed (#4089); it knows only local-tests.d lines.
3. Why was a used test deleted? retire_tests assumes tests/test_queue_N_steps.sh is only ever read by its own card; #4108 later made repin-queue-steps use one as a general pin test. Nothing checked for other users.
4. Why was 3998 retired early? "Every step passed" was taken as "applied". Step 5 of 3998 only schedules a detached runner (start-maintenance-detached.sh, #4087) and returns; the real work runs later and may abort. retire_steps never read the runner's result.
5. Why did nothing catch it before the PR? stray_steps_refs (#2963) only guards references to the steps file, not to the deleted test, and there was no test for any of these three cases.

## Why the system let it happen
Each new file that names tests (the allow-list, repin's default) and each new kind of step (detached jobs) added a hidden dependency on retire_tests, and no check ties them back.

## Fix (#4145)
In tools/approval-queue: (a) drop the allow-list line of each test retire_tests deletes; (b) skip the whole card (keep its steps file, test and conf lines, print the reader) when any other tracked file names its test (git grep at REF, outside the test itself, the steps file, the local-tests.d confs, the allow-list and wiki/, since docs do not run tests): the kept test reads the steps file, so keeping only the test still fails; (c) retire a steps file that runs start-maintenance-detached.sh JOB only when the newest maintenance-result.md (or its .shown copy) names every JOB, has no ABORTED or FAILED, and ends in "Done (exit 0)" or "Newer kernel installed". Test: tests/test_approval_queue_retire.sh, one mutant per fix caught. Long term (b) is generic: any future file that names a test protects it, so the next "new user of a test" needs no code change.

Sources: #4145, #2214, #2963, #4089, #4108, #4087.
