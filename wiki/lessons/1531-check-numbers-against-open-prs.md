# Lesson: a per-tree check cannot see a clash between two open PRs (#1531)
Topics: wiki-and-docs workers

Each PR passed `check-wiki-numbers` alone, so two PRs took the same NNNN. Compare a PR with the other open PRs (older number wins) and print the next free number. Offline must skip, never fail. Test with a fake `gh` on PATH.

**Lesson:** a same-file edit is not a clash; compare dir+NNNN with a different file name.
