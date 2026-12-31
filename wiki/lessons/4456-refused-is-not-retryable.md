# Lesson: a poster must tell a refusal (exit 2) from a transient failure, or it retries forever (#4456)
Topics: board-and-github

tools/post-p0-card-events retried every failed post; the evidence gate refuses with exit 2 and will refuse the same text again, so the note was resent every run. Pattern: exit 2 -> dead-letter row (card, event, text, first stderr line), mark seen; other non-zero -> bounded retries (3), then dead-letter. Also give fixed machine text the service voice so the gate does not apply at all.
