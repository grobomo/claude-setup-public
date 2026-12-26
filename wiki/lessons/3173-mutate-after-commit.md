# Lesson: commit the fix before a hand mutation, then undo it with git checkout; before the commit, checkout throws the fix away (#3173)
Topics: testing git

While proving #3173 I mutated tools/run-mutation by hand with sed and undid it with `git checkout FILE`. The fix was not committed yet, so checkout restored the old file and the fix was gone; the tests then still showed the old behaviour. Lesson 515 is the same trap.

How to apply: commit first (or undo with the reverse sed), or use tools/run-mutation, which works on a temp copy and never touches the tree.
