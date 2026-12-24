# Lesson: a list printed on one line needs a cap and a "+N more" tail, or one busy day makes it unreadable (#2572)
Topics: shell-and-scripts testing

The daily brief printed every merged PR and every quiet project number on one line; 30 PRs made a line too long for a phone. Now each such line shows at most 5 or 10 items, then "+N more" (and quiet shows the count first). Test it with a fixture far over the cap, not one just at it.
