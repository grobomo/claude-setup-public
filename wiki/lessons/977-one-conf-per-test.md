# Lesson: a bucket file invites appending, so give each test its own conf file (#977)

The rule "new test = new conf file" was already in tools/local-tests.d/README.md (decision 0065), but #801 mapped ten comms-app tests in one file, comms-app-py-tests-801.conf. It looked like the place for comms-app tests, so every later comms-app PR appended one line to its end. Two open PRs that both append to the same last line conflict on GitHub, and a PR needed a manual rebase.

#977 split it into 29 one-line files (comms-app-status-row.conf, ...). The runner globs `*.conf`, so nothing else changed.

- A file that holds a list of N things is an invitation to add thing N+1 there, whatever the README says. One file per thing removes the choice.
- Check a split like this by diffing the runner's own output, not the files: `tools/run-local-tests --list PATH`, sorted, before and after.

Check: `ls tools/local-tests.d/` has no new multi-line file per area; `tests/test_no_orphan_tests.sh` still passes.
