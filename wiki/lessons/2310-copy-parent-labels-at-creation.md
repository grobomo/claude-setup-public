# Lesson: a label the router needs on every sub-card belongs in the one function that makes cards, not in each caller (#2310)
Topics: board-and-github workers

Cards titled "(part of #N)" were filed by hand, by the merge sweep and by `board ensure`; each path had to remember card N's p0-of-M label, and 11 cards missed it, so the router held them back. Copying it inside `board add` (which `ensure` also calls) covers every path at once, and a `board lint` line catches cards made before the fix or outside tools/board.
