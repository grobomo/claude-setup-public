# Lesson: a manager OK on a protected PR is a comment review, and a 'changes' auto-review needs a waiver on record (#589)

`gh pr review --approve` on a PR from the same account fails (GitHub does not allow approving your own PR). The hand-merge path takes `gh pr review N --comment -b "Manager: OK on SHA7"` instead. Separately, an .ok file never overrides a 'changes' auto-review: when the manager accepts a gap (here, no browser screenshot because the browser env needs gsu), the waiver is posted on the PR first, so the record says why it merged.

Check: before a hand merge, the newest auto-review for the head is not 'changes', or a waiver comment exists.
