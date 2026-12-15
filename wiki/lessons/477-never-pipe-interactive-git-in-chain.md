# Lesson: never put an interactive git command in a command chain (#477)

While mutating a test I wrote `git checkout -p --` to undo the mutation. It waits for keyboard input, so the whole chain hung for 10 min, the mutation stayed in the file and the doc edits after it never ran. Restore with a plain `sed` back, or `git checkout -- FILE` (non-interactive).

Also: a log of "seen" events every run is not a count of alarms. Count streaks (first seen to fixed), or one 40 min problem scores 40 alarms.

Check: after a mutation run, `grep` the file for the mutated text before moving on.
