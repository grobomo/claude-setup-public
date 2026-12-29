# Lesson: subprocess.run(timeout=) kills only the direct child, and a grandchild that holds the pipes makes it wait past the timeout; run the step in its own session and kill the group (#4119)
Topics: shell-and-scripts testing
<!-- Index: Lesson: a timeout kills only the direct child (#4119) -->

What happened: the planner post (`tools/secretary say`) had a 2 s timeout in a test, but a post script whose own child kept running made the tick take 30 s, the child's full sleep. Python's `subprocess.run` kills the direct child on timeout, then calls `communicate()` again, which waits for end of file on stdout and stderr. The grandchild still holds them open.

Rule: for a step that may start children (a shell script, a CLI that runs hooks), use `Popen(..., start_new_session=True)` and on `TimeoutExpired` run `os.killpg(p.pid, signal.SIGKILL)` before the last `communicate()` (see `run_group` in modules/runner/start-planner-run).

Check: tests/runner/test_planner_repost_timeout.py starts a grandchild that writes its pid; it asserts the tick ends near the cap and the pid is gone. With `p.kill()` in place of `killpg` the test fails ("ends near the 2 s cap").

Source: Python docs, subprocess.run: "If the timeout expires, the child process will be killed and waited for" (https://docs.python.org/3/library/subprocess.html#subprocess.run).
