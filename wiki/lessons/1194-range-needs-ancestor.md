# Lesson: use `old..new` only if old is an ancestor of new; after a rebase use the merge-base (#1194)

After a rebase the old remote sha still exists but is not an ancestor, so `old..new` lists everything main changed. Check `git merge-base --is-ancestor old new`, else fall back to `BASE...new`. Test both with a stub runner that records its arguments.
