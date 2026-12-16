# Lesson: read a field before code that swaps the variable for a different shape (#759)

`secretary close()` loads `row = (issue, status, repo, kind, title)`, then the p0 branch (#427) replaces `row` with a 3-tuple `(issue, status, repo)`. A new check `row[3] == "review"` placed after that branch crashed with `IndexError` on a p0 item, never on a review item, so the new test file passed and only the older p0 test in `test_secretary_say.sh` caught it.

- Copy the field you need into its own name (`kind = row[3]`) before any branch that rebinds the tuple.
- After a change to a shared function, run every test file that calls it, not just the new one.

Check: `grep -n "row = " FUNCTION` before using `row[i]` late in a function.
