# Lesson: rerun a red PR-merge head once before filing a revert card (#3377)
Topics: workers testing

A flaky check on main used to file a "Revert?" card at once, and a worker then spent a run on a flake. tools/check-main-red now reruns the failed workflow runs of the head once (marker STATE_DIR/main-red/SHA.rerun), waits (pending checks mean no card), and files the card only if the head is still red. If no failed run can be listed or rerun, it cards at once, as before. tools/delegate also refuses a one-word TEXT (exit 2, no row): a bare "list" is not a job.

Check: bash tests/test_check_main_red.sh and bash tests/test_delegate.sh.
