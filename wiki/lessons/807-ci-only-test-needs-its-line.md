# Lesson: a CI-only test is untested until its CI line exists

PR 587 (#807) added a root test listed in tools/ci-only-tests.txt, with the workflow line only "in the PR body" (workers cannot push workflow files, #438). CI was green, but it never ran the test. The worker's local run (bash container) passed 12 of 13; when the manager added the line, debian:12 (dash) failed 5 of 13 (2026-12-16).

- Manager: before approving a PR with a "CI line in the PR body", push that line to the PR branch and wait for the run.
- Green CI only proves the tests CI runs. Check the job log names the new test file.
- Run shell tests under dash too (`sh` on Debian), not only bash.

Update 2026-12-16: the cause was not dash. An earlier test in the same CI job left accounts and an enabled timer behind (lesson 807-ci-tests-share-one-container). Read the failed log before guessing: a FAIL's "out:" looks empty when the output starts with a blank line.
