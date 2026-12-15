# Lesson: `git checkout -- FILE` cannot undo a mutation of a new file (#453)

I mutated a validator I had not committed yet and restored it with `git checkout -- FILE`. Git has no copy of an untracked file, so the command did nothing and the mutation stayed. I only noticed because I re-read the file. Also: a reusable workflow that keeps a fixed `concurrency` group lets a 3rd queued job cancel the 2nd (only one job can wait per group), so a batch must give each call its own group.

Check: for new files, back up into `mktemp -d` before mutating (or commit first), and `grep` the mutated line after restoring.
