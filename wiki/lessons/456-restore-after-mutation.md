# Lesson: restore a mutated file from a backup, not git (#456)

**Lesson:** `git checkout -- FILE` after a mutation check also throws away your own uncommitted edit to that file. Commit (or copy to a `mktemp -d` dir) before mutating, and restore from that.
