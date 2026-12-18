# Lesson: a sync trigger must include the installer itself (#1273)
Topics: workers deploy-and-services

PR 981 (#1235) changed only tools/setup-worker-account. It was not in its own `--list-sources`, so deploy-main's worker sync never ran and all 5 workers failed `--check` until a manual re-run.

- A "re-run when these files change" list must name the installer and every repo file it runs, not only the files it copies.
- Test it by grep: every `$R/...` path in the script is in the list, so a new step cannot be forgotten.
