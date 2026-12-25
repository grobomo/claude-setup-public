# Lesson: keep a mutation backup in a mktemp file, never a fixed /tmp name, and check the copy worked (#2917)
Topics: testing shell-and-scripts

While breaking a unit file on purpose, `cp FILE /tmp/bk` failed (another user owned /tmp/bk), the script went on, and `cp /tmp/bk FILE` "restored" that other file's content over the unit. The diff showed it at once; `git checkout` fixed it.

- Use `B=$(mktemp)` for the backup, or restore with `git checkout -- FILE`.
- Read `git diff` after every mutation run before committing.
