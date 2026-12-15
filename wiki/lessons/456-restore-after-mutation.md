# 456: restore a mutated file from a backup, not git

- Lesson: `git checkout -- FILE` after a mutation check also throws away your own uncommitted edit to that file.
- Rule: commit (or copy to a mktemp dir) before mutating; restore from that.
