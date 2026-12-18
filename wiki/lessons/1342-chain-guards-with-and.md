# Lesson: chain a guard with &&, never ; (#1342)
Topics: shell-and-scripts testing

On 2026-12-18 the manager ran a PR's test and then `tools/approve-pr` joined by `;`. The test path was wrong, so the test never ran, but the approval was written anyway. A re-run at the right path passed, so no harm, but nothing had stopped the approval.

The same mistake was in the merge train script: it ignored the exit code of `approve-pr`. When the tool refused (the auto-review asked for changes), the train merged anyway (PR 1045, follow-up #1343).

- Join a check and the step it guards with `&&`, so a failed or missing check stops the step: `bash tests/t.sh && tools/approve-pr N`.
- In scripts, test the exit code of every guard tool (`approve-pr`, `hand-merge-pr`, a test run) and stop on nonzero. Use `set -e` or `|| exit`.
Check: the test actually ran: look for its pass/fail line, not only for "no error".
