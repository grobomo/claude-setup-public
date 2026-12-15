# Lesson: one new file per row removes merge conflicts, and "x" mode guards it (#294)

A shared changelog edited by several workers conflicts on every concurrent push. Writing each row as its own new, uniquely named file (UTC time + worker + slug) means a stale clone can always `pull --rebase` cleanly. Open the file with exclusive-create ("x") so a name clash fails loudly instead of overwriting someone's row. A mutation (changing "x" to "w") is caught by the test.

Check: `bash tests/test_log_server_change.sh`.
