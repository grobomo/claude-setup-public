# Lesson: a new file is not in git, so `git checkout -- FILE` cannot undo its mutation (#479)

I mutated my new, uncommitted script and ran `git checkout -- FILE`: "did not match any file". The mutation stayed. Restore a new file with the reverse `sed`, or commit first, then mutate.

Check: after restoring, `grep -c` the original text and rerun the test: it must pass again.
