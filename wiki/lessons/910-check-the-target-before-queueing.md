# Lesson: check that the target exists before you queue work for a retrying sender, and teach the sender which errors are permanent (#910)

2026-12-16 the manager ran `secretary say OWNER/public-repo#831`, but card #831 lives in the board repo. `say` only checked the text, so it queued the note; the relay then logged "relay FAILED: gh: Not Found (HTTP 404)" on every tick and the note never reached the user. Two gaps, one in each half of a queue:

- The producer (`say`) is the only place that knows the caller is still there to fix a typo. One cheap lookup (`gh api repos/R/issues/N`; PRs answer there too) turns a silent forever-failure into an immediate refusal with a hint ("board cards live in the board repo"). Only a clear "does not exist" (HTTP 404) refuses; any other error (network, gh missing) queues as before with a warning, because the relay retries those and they usually heal.
- The consumer (`relay`) treated every error as temporary. A retry loop needs a "permanent" class: after 3 tries ending in 404 the row is marked dead (a `last_error` prefix, no schema change, so the read-only watchdog needs only a changed query), printed once, and skipped from then on by relay, `status` and the office watchdog.

Gotcha: a new GitHub call in a shared command changes the output of every test whose fake gh does not answer it. Run all tests that call the command (`grep -rl 'secretary say' tests`), not just its own test file.

Check: `bash tests/test_secretary_say.sh` (N1-N10) and `bash modules/claude/office-watchdog/tests/test_check_office.sh` ("dead row").
