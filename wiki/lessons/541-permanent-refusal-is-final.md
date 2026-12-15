# Lesson: a background poster must treat a permanent refusal as final, not as retry (#541)

The gsu watcher retries a failed note on the next pass, which is right for a glitch (network, timeout). But `secretary say` also refuses on purpose when the issue has an open question ("would hide the open question"). That never clears by itself, so the unit failed every minute on one issue (#468) and filled the journal.

Rule: sort failures into transient (retry) and permanent (log once, mark done, move on). Match the refusal narrowly: exit code AND message, so any other failure still retries. Keep what matters flowing (here the gsu-done item and audit record).

Check: tests with a fake tool that refuses (rc 0, marked seen, quiet second pass) and fakes with the same text but another exit code, or exit 2 with other text (still rc 1, not seen).
