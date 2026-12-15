# Lesson: in a job that can be killed, do the side effect first, then record it as done (#609)

The Reddit broker inserted each query into its "answered" table right after asking, but posted the one summaries comment only at the end. A router kill (the wake script stops it at 960 s; the 3 queries could take 600 s) after query 1 marked it answered with no comment, so the worker never saw it. Fix: one comment per query, the row only after its comment, plus a total time budget; leftover queries run next tick. Worst case now is one duplicate comment, never a lost answer.

Check: for any "mark done" write, ask what a kill between the work and the write leaves behind; prefer a duplicate over a loss. Test with a stub that hangs under a short budget.
