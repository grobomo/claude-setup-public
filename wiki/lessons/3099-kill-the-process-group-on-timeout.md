# Lesson: a subprocess timeout must kill the whole process group, or a grandchild holding the pipes blocks the caller (#3099)
Topics: testing

`subprocess.run(..., capture_output=True, timeout=T)` kills only the direct child on timeout, then waits for the pipes to close. A grandchild (for example `sleep 30` forked by a `sh` script) keeps them open, so the call blocks for 30 s instead of T.

Fix: `Popen(..., start_new_session=True)` and on `TimeoutExpired` call `os.killpg(p.pid, SIGKILL)`. If the output is not needed, send it to DEVNULL so no pipe can hold the wait.

Test: a fake sensor `sleep 30` with a 0.5 s timeout must return in under 10 s. Reverting to a direct-child kill made it take 30 s (tools/run-pain-detectors, tests/pain/test_run_pain_detectors.py).
