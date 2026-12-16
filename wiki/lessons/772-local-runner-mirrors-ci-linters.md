# Lesson: the local test runner must run the linters CI runs, or "local tests pass" means less than it says (#772)

PR 548 (#768) reported "local tests: all pass", then CI's shellcheck job failed on SC1007 (`REPO= ` in a test). `tools/run-local-tests` ran the test suites mapped to the changed paths, but none of CI's ~36 shellcheck steps. A lint error cost a CI round trip (7-20 min) and a fix run.

Fix: run-local-tests now lints the changed shell files with the server's shellcheck, using the flags CI uses (none: CI's `-s sh` / `-s bash` steps only cover files whose shebang already names that shell, so plain shellcheck picks the same dialect).

Pattern: when a CI job checks something cheap and deterministic (lint, format), mirror it in the local pre-push runner, scoped to the changed files. Read the CI flags, do not guess them. Skip with one line when the tool is missing, so the runner stays portable.

Check: on a scratch branch, add a known lint error to a changed file and run the local runner; it must exit 1 and name the rule (here: `FAIL shellcheck: ...[SC1007]`).

Update 2026-12-16: match the severity and the file list too, not only the flags. run-local-tests ran shellcheck at default severity on every changed shell file, but the full lint (#773) uses `-S warning`, and many files had no CI step at all. Old info notes (SC2016) and warnings in never-linted files then failed every worker PR that touched them (PRs 552, 555). Fixed in PR 552 (`-S warning`). Check: a file with only a note must pass both locally and in CI.
