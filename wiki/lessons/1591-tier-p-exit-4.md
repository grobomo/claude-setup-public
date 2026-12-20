# Lesson: a helper's "soft" exit code is not a failure; map every documented exit code, not just 0 and 1 (#1591)
Topics: testing

approve-pr treated only exits 0 and 1 of check-protected-paths as answers, so exit 4 (tier P) looked like a failure and the manager retried for nothing. Read the callee's documented exit codes and test each with a stub (CHECK_PROTECTED), keeping unknown codes fail-closed.
