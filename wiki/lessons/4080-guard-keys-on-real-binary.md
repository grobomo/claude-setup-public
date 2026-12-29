# Lesson: a "no writes from tests" guard must key on the real binary, not only on a temp HOME (#4080)
Topics: testing board-and-github

The hermetic runner (tools/run-local-tests) gives every test a temp HOME, and hundreds of tests run tools that call a FAKE gh with that HOME. A guard that refused every gh write under a temp HOME would break them all. The guard in tools/gh_limit.py (guard_refusal) refuses only when the gh it would run lives outside the temp dirs, that is the real one. The fake a test writes into its own mktemp dir still runs.

Gotcha found while testing it: a test case that means "real HOME" fails inside the runner, because the runner's HOME is itself a temp dir. Set a non-temp HOME explicitly (tests/test_gh_shim_write_guard.sh W12).

Source: wiki/rca/0040-tests-leak-to-real-board.md, #4080.
