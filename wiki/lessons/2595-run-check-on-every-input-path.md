# Lesson: a check must run on every path that can break it (#2595)
Topics: testing ci

The retired-timer check lived in a root-only container test mapped to the claude-user job. A PR that only added a file to retired-units.d never ran it, so main went red (#2585). Fix: put a check that needs no root in its own test and map it to every input (script and retired-units.d) in tools/local-tests.d.

Check: `tools/run-local-tests` for a retired-units.d-only change lists the test.
