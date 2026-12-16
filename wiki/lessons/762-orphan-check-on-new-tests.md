# Lesson: Run a guard when the thing it guards changes (#762)

Date: 2026-12-16. Source: PRs 529 and 537 both failed CI "wiki" with `FAIL orphan test` (#473).

**Lesson:** tools/run-local-tests picks tests by path prefix. The orphan check was mapped only to its own files, so a worker who added a new `tests/test_*.sh` never ran it locally, and CI caught it later. Map a guard to the paths it guards (`tests/test_`, `modules/`), not only to the guard's own files.

Check: add a new unregistered `tests/test_x.sh`, run `tools/run-local-tests tests/test_x.sh`, expect `FAIL orphan test`. The check reads `git ls-files -co`, so untracked files count too: no `git add` needed.
