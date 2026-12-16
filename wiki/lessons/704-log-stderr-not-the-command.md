# Lesson: when a child command fails, log its exit code and stderr, not str(CalledProcessError) (#704)

L2 triage called `secretary say` with `check=True` and logged `f"secretary: {e}"[:200]`. Python's `str(CalledProcessError)` is `Command '[...every argument...]' returned non-zero exit status 2`: the whole argv, here the full comment text. stderr was not captured at all (it went to the caller's log, cut to one line). So 24 refused posts on 2026-12-15 left only "returned non-zero exit status 2" in l1.log and the cause could not be found afterwards.

Fix: run the child with `stderr=subprocess.PIPE`, pass the text on to our own stderr, and log `exit N: FIRST-300-CHARS-OF-STDERR` (`err_text()` in modules/l1-support/triage-issue-with-l1).

Check: for every `check=True` call whose error ends up in a log, ask "if this fails at 3 am, does the log line say WHY?". Make a fake that fails with a marker on stderr and test that the marker reaches the log. Source: Python docs, subprocess.CalledProcessError (https://docs.python.org/3/library/subprocess.html#subprocess.CalledProcessError: "stderr: Stderr output of the child process if it was captured by run(). Otherwise, None").
