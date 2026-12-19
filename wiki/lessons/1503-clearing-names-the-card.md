# Lesson: a timer that reads a transcript must not re-claim a card the transcript was clearing (#1503)
Topics: general

The task-line timer asks a model which card the manager worked on last. When the manager clears a stale card, the transcript names that card, so the model named it and the timer put it back in Now (#1420). Fix: `tools/doing ""` records the cleared card and time (`<name>.cleared`); the writer refuses that card for 30 min. Pattern: when a human undoes an automatic state, record the undo, so the next automatic run does not redo it from the same evidence.
