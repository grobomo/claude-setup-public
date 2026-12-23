# Lesson: a read-only run must switch to a fresh origin/main first, or it reads a stale PR branch (#2430)
Topics: workers

A split run (part of #1728) grepped its clone while the tree was still on the last PR branch, and proposed README work that origin/main already had. "git fetch; read origin/main" in the prompt was not enough: fetch updates the ref, not the files on disk. The split prompt now says: git fetch, then git switch --detach origin/main before reading anything; if the switch fails, read only with git show origin/main:PATH and git grep PATTERN origin/main, and say so.

Check: bash tests/test_split_rules_fresh_main.sh
