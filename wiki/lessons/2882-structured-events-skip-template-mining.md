# Lesson: when our own parts emit the event kind, "new or unusual" needs a kind count, not a log-mining model (#2882)
Topics: wiki-and-docs general

Log anomaly projects (Drain3, loglizer) spend most of their work turning free text into event kinds. Our parts can write structured lines with a `kind` field, so a per-kind hourly count over 14 days gives "new kind", "rate spike" and "gone quiet" in a few lines of code, with nothing to vet or install. Two traps the plan review caught: the baseline must not learn from failed events or its own alarms (else a long fault becomes "normal"), and readers of a rotated file need a sequence-number cursor, not a byte offset. See wiki/plans/master-log.md.
