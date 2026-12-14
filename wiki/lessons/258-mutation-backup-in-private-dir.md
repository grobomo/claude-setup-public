# Lesson: back up a file in a private temp dir before mutating it (#258)

I ran a mutation loop that did `cp FILE /tmp/m.bak`, mutated FILE, ran the tests, then `cp /tmp/m.bak FILE`. `/tmp/m.bak` already existed and belonged to another user, so the first `cp` failed silently inside the loop. The "restore" then copied that stranger's file over my script, and every later mutant stacked on top. I noticed because the test output showed whole test groups failing, not the single test a mutant should break.

Rules: back up into `mktemp -d` (always yours, mode 700), stop if the backup `cp` fails, and check that the mutant really changed the file (`cmp`) so a no-op mutant cannot "pass". After the loop, rerun the full test and check `git status`.

Check: a mutant run should show exactly one FAIL line per mutant, and the final run shows all tests passing again.
