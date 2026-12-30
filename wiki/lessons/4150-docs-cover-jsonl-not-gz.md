# Lesson: a retention setting only covers the file types its docs list (#4150)
Topics: testing wiki-and-docs

cleanupPeriodDays cleans .jsonl transcripts and related dirs, not .jsonl.gz. Read the "Cleaned up automatically" table before trusting a knob, and prune the uncovered files yourself. **Lesson:** write the setting only when absent so an owner's value survives.
