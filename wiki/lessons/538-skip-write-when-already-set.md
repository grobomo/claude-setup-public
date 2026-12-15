# Lesson: when a settings value is already right, do not rewrite the file (#538)

The hide-pr-attribution installer sets one key in a user's settings.json. If the key is already the wanted value, it exits without writing and makes no backup, so a hand-set file stays byte for byte the same. A rewrite would at least reorder or reformat the JSON and leave a stray backup.

Check: test 3 in modules/claude/hide-pr-attribution/tests compares the file hash before and after a second run.
