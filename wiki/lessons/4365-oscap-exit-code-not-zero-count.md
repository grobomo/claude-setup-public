# Lesson: a scan count piped through `|| true` turns a tool error into 0 failures (#4365)
Topics: shell-and-scripts deploy-and-services

The CIS role counted failing rules with `oscap ... | grep -c fail || true`. A broken oscap (bad profile, missing data stream) gave exit 1 and no output, so the count was 0 and the play looked clean.

- Keep the tool output in a variable and its exit code; only 0 and 2 (oscap: all pass, some fail) are results. Anything else prints the error and fails the task.
- Put the scans in their own task file with the binary path as a variable, so a test plays them with a stub that exits 1.
- A dry run on a host without the tool must say "would scan", not fail.
