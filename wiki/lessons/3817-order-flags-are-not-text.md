# Lesson: a flag that only orders items must never be written into the output (#3817)
Topics: planner
A sort flag (bleed) leaked into item lines and the header as tag text. Sort on the flag, render nothing of it. Test: render one flagged and one plain item; assert no tag text and the flagged one first.
