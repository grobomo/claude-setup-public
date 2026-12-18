# Lesson: when every merge makes the others stale, update one PR at a time and let a pure main merge keep its approval (#1287)

Topics: workers testing

"CI must have run on the current main" (#1281) is right, but the sweep updated every behind PR at once. Each merge then made all the others stale again, each update cost a CI run and a new manager OK, so approved PRs starved each other (PRs 1013 to 1018, 2026-12-17). Decision 0114 chose a serial train. While this PR was open, main got the same rule in the sweep (#1357, one refresh slot) and the sweep OK carry (#1317, tools/carry-pr-ok), so this PR keeps only the part main lacks: tools/hand-merge-pr updates a behind branch itself and accepts an OK on an older head that only merged main in. The sweep is main's version; test_merge_train.sh now checks main's slot wording. Lesson: before a long card, re-read main for a card that does the same thing (the rebase conflict was two implementations of one idea).

The OK carries over only when it is provably the same review: the old head is an ancestor, every new commit is on main or a merge of main, and `git patch-id --verbatim` of merge-base..head is equal. Plain `git patch-id` ignores whitespace, so a whitespace-only change would have passed. A file OK (approve-pr) is carried by the sweep (tools/carry-pr-ok); an OK review on GitHub is trusted only inside hand-merge-pr, because workers post as the same login.

Check: `bash tests/test_merge_train.sh` (3 behind PRs merge one by one, no manual refresh), `bash tests/test_ok_carry.sh` (real git: accepts a main merge, refuses an extra commit, a changed patch, a rebase, a newer send-back), `bash tests/test_hand_merge_carry.sh`.

Second point: a test that builds git repos must `unset $(git rev-parse --local-env-vars)` first. The pre-push hook exports GIT_DIR, so my test's `git -C tmpdir commit` went into the real repo: it moved the shared local `main`, left a rebase state in my worktree and committed junk on my branch (never pushed; repaired from the reflog). Check: run the test with GIT_DIR set and compare `git for-each-ref` before and after.
Two older tests (test_lessons_layout, test_run_local_tests) had the same flaw and polluted the repo on every push with the hook on; they unset it now too.
