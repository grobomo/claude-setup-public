# Lesson: a test file named in CI may only be linted, never run (#279)

PR 78 added `test_audit_gsu_file.sh`, and CI "covered" it: the `shellcheck modules/claude/sudo-window/tests/*.sh` line picks up every new test file by glob. But shellcheck only lints the script; nothing executed it. Every other test in that module had its own `run: bash ...` line, and the new one had none. CI was green either way. The worker caught it by searching the workflow for a line that runs the file, finding none, and saying so instead of claiming coverage. PR 84 added the run line.

Check: after adding a test, grep the CI job log (not the workflow) for one of its PASS lines, e.g. `gh run view --job ID --log | grep "PASS  1"`. No line in the log = the test did not run.
