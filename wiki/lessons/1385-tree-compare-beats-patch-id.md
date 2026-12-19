# Lesson: compare trees, not patch-ids, to carry an approval (#1385)

`git patch-id` hashes context lines, so a main edit next to a PR hunk drops a valid OK. `-U0` fixes that but also drops where a line sits: the same added line at line 4 or line 16 gives the same id, so moving approved lines (out of an `if` guard) would keep the OK. Rebuild the head instead: `git merge-tree --write-tree OLD M` must exit 0 and its tree must equal `HEAD^{tree}`. A main-only change merges clean to the same tree; any moved or edited PR line gives another tree. Test the moved line, and mutate the compare to always-true: the test must fail. Edits must sit inside the merge commit, or the own-commit check hides the compare.

Topics: workers shell-and-scripts
