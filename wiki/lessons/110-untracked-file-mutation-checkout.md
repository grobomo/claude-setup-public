# Lesson: `git checkout` cannot undo a mutation in an untracked file (#110)

I mutated three lines of a brand-new module (`client_errors.py`, not yet committed) to prove the tests catch them, then ran `git checkout -- FILE` to restore. For an untracked file that does nothing, so the mutations stayed in and I only noticed because I grepped the lines after. The worker-notes rule "restore with git checkout" assumes the file is tracked.

Rule: `git add` the new file first (then `git checkout -- FILE` restores the staged copy), or back up into `mktemp -d`.

Check: after every mutation run, `grep` the mutated line or `git diff` the file, and rerun the tests green.
