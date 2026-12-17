# Lesson: text from a PR body that a script runs must pass a read-only allowlist, never a shell (#1139)

The live check runs lines a worker wrote in the PR body. A PR body can be edited by anyone with write access, even after the merge and review, so "bash -c LINE" would let an edit run anything as the deploy user. tools/run-live-checks splits each line into an argv list (no shell), refuses shell characters, and allows only read-only shapes: curl to 127.0.0.1 or localhost, grep and test on files inside the live tree, and test files under tests/ (reviewed code in the repo). A refused line is reported as a failure, so a bad check is seen, not silently skipped.

Check: tests/test_run_live_checks.sh "unsafe lines refused, nothing removed" (rm, /etc/passwd, an outside URL, `;`, grep -f).
