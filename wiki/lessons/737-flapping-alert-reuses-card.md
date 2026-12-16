# Lesson: a flapping alert reuses its card (#737)

**Lesson:** remember the alert's card after it resolves. If the number is dropped on recovery, the next failure cannot find the old card and opens a twin (5 "cpu-load failing" cards).

- Check the old card is still open before reusing it; closed -> new card.
- When the lookup itself fails (gh down), do nothing and retry: a late alert beats a twin.
- A "done" step that used to clear state (verify) needs its own flag (`verified`) once the state is kept, or it repeats every run.
