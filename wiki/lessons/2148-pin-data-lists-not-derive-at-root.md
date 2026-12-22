# Lesson: a root script should read a pinned list, not derive it from the repo at run time (#2148)
Topics: board-and-github workers

The retire batch needs the fold/retire timer list. `tools/inventory-timers --plan` reads the repo tree, which is not under /opt/claude-setup. So the list is a plain file, `modules/cutover/retire-timers.txt`, pinned by sha256 in the steps file (what root runs is exactly what was reviewed), and a test keeps it equal to the inventory plan so it cannot drift. Also: a gsu-file DEST folder needs its own allowlist prefix, and the plan test must copy every pinned file into its throwaway repo.
