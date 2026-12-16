# Lesson: a grep guard misses args built in a variable; test the call itself (#768)

The #766 grep test (G1) looks for `"say"` next to an `f"#{..}"` literal. Two more callers sent a bare #N to `secretary say` and it never saw them: watch-gsu-runs passes `n`, already "#8" from the plan title, and run-health-checks builds `say = [..., "say", ...]` once and later calls `say + [f"#{n}", msg]`. Only running each caller against a fake secretary showed the real argument.

Second find: the health-check test set no REPO, so the new code read the real `~/.config/claude-setup/board.env` and the test output named the live board repo. A test must pin every config source the code reads (env and file path, here REPO and BOARD_CONFIG), or it passes or fails by the server it runs on.

Check: for a "never pass X" rule, a fake that refuses X in each caller's own test; and grep a test's output for a real config value before trusting it.
