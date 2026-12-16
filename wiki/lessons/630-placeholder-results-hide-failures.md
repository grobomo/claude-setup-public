# Lesson: a hard-coded "not done" result is a bug waiting to be noticed (#630)

`stop_all` wrote "remote: not saved" for remote workers: a placeholder that looked like a result, so no one saw it was a gap. When a code path skips a step, either make the step work or fail loudly (alert, flag), never log a constant that reads like an outcome. Also: when two paths (local, remote) need the same logic, move the logic into one file both run, instead of copying it into the second path.

Check: grep for string literals in journal lines that end in "not saved", "skipped", "n/a".
