# Lesson: a mutation "CAUGHT" counts only if a named test failed (#835)

On #835 I passed `bash $F/../tests/x.sh` to `tools/run-mutation`, where `$F` was a file, not a folder. The path did not exist, bash exited non-zero, and every mutant printed CAUGHT, though no test ran. Re-run with the right path: CAUGHT again, but now with "passed 28, failed 2", the real proof.

- A test command that cannot start "catches" every mutant.
- Show the summary line (`passed N, failed M`) or the FAIL line in the PR, not only CAUGHT.
- Also log silence is not a reason: a wrapper that writes errors to its own log file leaves the journal with "status=1/FAILURE" and nothing else. Put one reason line on stderr before a non-zero exit.

Check: run the unmutated test command once first; it must print its pass summary.
