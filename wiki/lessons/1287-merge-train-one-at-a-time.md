# Lesson: when every merge makes the others stale, update one PR at a time and let a pure main merge keep its approval (#1287)

Topics: workers testing

"CI must have run on the current main" (#1281) is right, but the sweep updated every behind PR at once. Each merge then made all the others stale again, each update cost a CI run and a new manager OK, so approved PRs starved each other (PRs 1013 to 1018, 2026-12-17). Decision 0114 chose a serial train. While this PR was open, main got the same rule in the sweep (#1357, one refresh slot) and the sweep OK carry (#1317, tools/carry-pr-ok). The serial train and the carry-over in the sweep are main's version; this PR builds only the part main lacked: tools/hand-merge-pr updates a behind branch itself and accepts an approve-pr OK on an older head that only merged main in, by calling tools/carry-pr-ok (one trust check, not a second one). carry-pr-ok gained rule d: no send-back comment newer than the old OK (comments unreadable: no carry). Lesson: before a long card, re-read main for a card that does the same thing (the rebase conflict was two implementations of one idea).

The OK carries over only when it is provably the same review: the old head is an ancestor, every commit after it is a merge of main, the PR's own patch-id (`git patch-id --stable`, which ignores whitespace) is equal, and no send-back is newer than the OK. An OK that exists only as a GitHub review no longer carries; the manager runs approve-pr.

Check: `bash tests/test_carry_pr_ok.sh` (rule d: newer send-back, older send-back, unreadable comments), `bash tests/test_hand_merge_carry.sh` (real git: main merge merged, extra commit refused), `bash tests/test_merge_train.sh`.

Second point: a test that builds git repos must `unset $(git rev-parse --local-env-vars)` first. The pre-push hook exports GIT_DIR, so my test's `git -C tmpdir commit` went into the real repo: it moved the shared local `main`, left a rebase state in my worktree and committed junk on my branch (never pushed; repaired from the reflog). Check: run the test with GIT_DIR set and compare `git for-each-ref` before and after.
Two older tests (test_lessons_layout, test_run_local_tests) had the same flaw and polluted the repo on every push with the hook on; they unset it now too.
