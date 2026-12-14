# Lesson: a repo-wide lint test must be in a CI job that runs on every path it scans (#429)

`tests/test_level_names.sh` greps modules/, tools/, tests/, wiki/ and .github/ for the old level name. It was only in `tools/local-tests.conf`, in no workflow, so #414 merged a regression (`BOARD_AS L1..L4` in tools/board) and main stayed red unseen until a worker ran it by hand on another PR. Path-gated jobs (test-modules, select-ci-jobs) cannot hold such a test: they run when one of their named files changes, not when any file in a whole tree does. The fix is to run it in check-wiki and widen that workflow's trigger paths to the dirs it scans. That is a workflow change, so the manager applies it: worker tokens lack the GitHub `workflow` scope and the push is refused.

Second point: when a rename gives an old name a new meaning (L1 = receptionist now), a "no bare L1" test needs a sign of the new scheme, not a list of lines. The old scheme had no L4, so a line that also names L4 is new.

Check: for a new test, `grep -rn TESTNAME .github/workflows` must hit, and the job's trigger paths must cover every dir the test reads.
