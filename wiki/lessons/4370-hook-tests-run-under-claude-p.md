# Lesson: a Stop-hook test run by a worker must fake a non-headless claude parent (#4370)
Topics: workers board-and-github

The Stop hook walks its parent processes and skips when it finds `claude -p`. A worker runs tests under `claude -p`, so a test that pipes straight into the hook sees no block and fails only for workers. Run the hook through a tiny fake `claude` script (no -p) as its parent, as tests/test_correction_gate.sh does.
Also: a mutation that leaves the result unchanged (here, dropping a pre-check that a later check repeats) is "not caught" for a good reason; invert the real check instead.
