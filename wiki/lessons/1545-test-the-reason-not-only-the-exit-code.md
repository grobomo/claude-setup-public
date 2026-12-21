# Lesson: when a guard denies for two reasons, test the message, not only the exit code (#1545)
Topics: security testing

My first test for "an OK from another login is ignored" expected exit 2. It passed even with the check removed: a protected PR is denied anyway (use hand-merge-pr), so the mutation survived. Assert the reason text ("Review it, then post") so the test fails when the wrong path denies.

Check: `tools/run-mutation` on the login comparison must make the test fail.
