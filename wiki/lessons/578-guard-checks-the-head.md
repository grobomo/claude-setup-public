# Lesson: an approval guard must bind the OK to the head commit (#578)

The merge guard accepts a "Manager: OK" review only when the review's `commit_id` equals the PR's current head. A plain "is there an OK on this PR?" check would let a later push ride on an earlier OK: the reviewed code and the merged code differ. GitHub's review API returns `commit_id` per review (https://docs.github.com/en/rest/pulls/reviews), so the binding costs one comparison.

Same idea as `--match-head-commit` in `tools/self-merge-pr`: whatever was checked must be exactly what lands.

Second point: a hook that blocks on text in a command must ignore quoted data, else a commit message that mentions `gh pr merge` gets blocked (lesson 61 had this for sudo). Reuse `shell_text()` from `block-sudo-probes.py` instead of writing a second quote stripper.

Check: `bash modules/claude/continuous-work/tests/test_guard_protected_merge.sh`; the case "OK on an older commit -> deny" must say ok.
