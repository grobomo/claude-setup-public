# Lesson: to prove a main-merge left a PR's own change alone, compare `git patch-id --stable` of the diff against each merge-base (#1317)
Topics: board-and-github testing

A manager OK is tied to one head commit, and every main-merge makes a new head. Re-approving by hand looped on a busy main (PRs 1031, 1033). The safe test that "nothing the manager saw changed" has two parts: every commit after the OK on the first-parent chain is a merge whose second parent is on main, and `git diff $(git merge-base origin/main X) X` gives the same file list and patch-id for the old and new head. Patch-id ignores line numbers, so main moving code above the PR's hunk still matches; a conflict resolved by an edit changes the hunk and does not.

- Test it with a real throwaway repo (bare origin plus `refs/pull/N/head`), not a fake git: the edge cases live in git itself.
- A mutation that drops one check can survive because another check also catches the case (here a side-branch merge also changes the patch). Assert the reason text, so each check is tested on its own.

Check: `bash tests/test_carry_pr_ok.sh` passes 14/14.
