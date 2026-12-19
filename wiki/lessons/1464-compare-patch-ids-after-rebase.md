# Lesson: after a PR is rebased, compare the changed lines with the approved head before re-approving (#1464)
Topics: board-and-github testing

On 2026-12-18 PRs 1145 and 1186 were rebased after approval, so their head SHA no longer matched the `.ok` file and the merge sweep skipped them. For 1145 `git patch-id --stable` was the same on both heads, so the approval carried over. For 1186 the patch-id changed only because main had added lines next to the PR's lines in `router.conf`, which moved the context. The +/- lines were the same.

- Same patch-id: the diff is the same; re-approve without a new review.
- Different patch-id: compare only the +/- lines. If they match, only the context moved. If they differ, do a full review.

Check:
```
b=$(git merge-base origin/main $S)
git diff $b $S | git patch-id --stable
git diff $b $S | grep -E '^[-+][^-+]'
```
Run it for the old and new head ($S), then diff the outputs.
