# Lesson: commit (or stash) your change before a mutation check that restores with git checkout (#455)

The worker-notes rule says "restore with `git checkout -- FILE`" after a mutation. I ran the mutation on a file whose real edits were not committed yet. `git checkout -- FILE` restores the file to HEAD, not to "before the mutation", so it wiped my uncommitted change along with the mutation. The tests showed it at once (the file matched HEAD again), and I re-applied the edit from the script I had used.

Rule: `git checkout -- FILE` is only a safe restore when the working copy equals a commit. Commit the change first (a WIP commit is fine), then mutate, then `git checkout -- FILE`. Otherwise back up into `d=$(mktemp -d)`.

Second point from the same card: a mutation that a test does NOT catch tells you which test is weaker than it looks. Dropping "Pending approval" from the app's `board list` call failed only BG3 (the logged arguments). BG6 still passed because its fake board prints the card whatever arguments it gets.

Check: after the restore, run `git diff --stat FILE`. It must still show your change.
