# Lesson: a "no re-ask" guard must exempt repeats that are there by design (#420)

The #420 guard refuses the same ask marker on a second issue within 24 h. Every Verify post carries the same How-to-test buttons (`ok|problem`, board TEST_ASK), so the second verify of the day was refused and cards could not reach Verify.

Rule: before you add a guard that blocks duplicates, list the senders that repeat on purpose (templates, standard buttons) and exempt them by name. Add a test that sends the template twice.

Check: tests/test_secretary_say.sh R6/R7 pass, and removing the exemption makes both fail.
