# Lesson: push the tag's commit, not the annotated tag object, to a branch (#1451)
Topics: general

Why: `git push origin TAG:refs/heads/prod` is rejected with "invalid new value provided" when TAG is annotated: a branch must point at a commit. Use `git rev-parse TAG^{commit}` as the source. Rollback to an older tag is not a fast-forward, so it needs a forced push (--force-with-lease on the prod value seen), only after the tap (decision 0122).
