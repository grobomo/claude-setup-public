# Lesson: run-mutation needs tar, which a fresh box may lack (#648)

`tools/run-mutation` stops with "needs tar" when tar is not installed, and a worker has no sudo to add it. Fall back to a mutation on a temp copy of only the files the test uses (mktemp -d, cp, sed, run the test, rm the copy). Never mutate the real tree.

Check: `command -v tar` before relying on run-mutation.
