# Lesson: a fake tool added to a shared test fixture must be silent by default, or it breaks every "the sweep says nothing" check (#1441)
Topics: testing ci

The merge sweep test asserts that some passes print nothing (non-worker branch, #732). A fake rerun-network-flakes that always printed a "rerun" line made the sweep log it on every pass, and two unrelated tests failed. Fix: the fake prints only when a flag file exists, and only the new test creates it.

Also: a rerun guard needs a hard cap (`run_attempt < 3`), because a real failure can print the same text as a network error (a test that hits the network).
