# Lesson: a fixed sentence a bot posts can prove itself by quoting its own source line with a path:line evidence tag (#3672)
Topics: board-and-github workers

The planner's How-to-read line was refused by the claim gate (#1607) because the gate's model read it as an unproven claim. A pure quote line `"..." (evidence N)` whose text is word for word in entry N skips the model (prepass in tools/check-claims). Entry N is `modules/runner/start-planner-run:LINE`, the line of the constant itself.

- Compute LINE and the quoted literal from the file at run time (how_source()), never by hand: an edit above the constant would move it.
- The gate shows a path:line entry as a window of numbered lines, so the quote must fit inside one source line: quote the first string literal only.
- Test against the real gate with a fake model that refuses everything; a control case proves the fake really refuses.
