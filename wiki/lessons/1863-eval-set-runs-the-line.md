# Lesson: `eval "set -- $cmd"` runs the command text, so use `( eval "$cmd" )` in a runner (#1863)
Topics: shell-and-scripts testing

A job runner read lines of "name TAB command" and did `eval "set -- $cmd"; "$@"`. The `eval` already executes shell syntax in the line (`; exit 1` ended the runner itself), so the fake jobs in the test ended the whole run. Run each line in a subshell: `( eval "$cmd" ); rc=$?`. A test with a fake job that exits 2 in the middle caught it. Also: `tools/run-mutation` mutates a copy, so a test that reads sibling files by path from the real tree is not affected; mutate a copy of the directory by hand for those.

Check: `bash modules/monitoring/security-checks/tests/test_security_checks.sh`.
