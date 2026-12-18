# Lesson: hash `git diff -U0` so context lines cannot change a patch-id (#1385)

`git patch-id` hashes context lines, so a rebase that only touches lines near a hunk gives a new id and drops a valid OK. `-U0` leaves just the +/- lines (patch-id ignores line numbers already), so only a real change to the PR's own lines breaks the match. Test the context-only case with a main edit two lines from the hunk (adjacent edits conflict in git).

Topics: workers shell-and-scripts
