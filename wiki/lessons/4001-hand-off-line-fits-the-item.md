# Lesson: a status line must say who wrote it, or no writer can tell its own words from the manager's (#4001)
Topics: board-and-github testing
<!-- Index: Lesson 4001: a task line carries a "by" mark || hand-off text fits the item kind -->

- What happened: for 3 minutes the task line read "#450 reading your comment" while the manager handled a gsu run item on a closed card (#3957, part of #1728). The secretary wrote one text for every item kind, and every guard recognised a hand-off only by its fixed tail "reading your comment".
- Fix: the .task file keeps a `by` mark ("" tools/doing, "hand", "secretary", "timer"). The hand-off text now fits the item kind (tools/secretary hand_line); the guards ask `is_hand`, not the tail. The transcript timer may replace a same-card phrase it or the secretary wrote, never tools/doing words.
- Rule: when two writers share one field, store the writer next to the value. A text marker in the value limits what the value can say.
- Related: wiki/rca/0007-status-line-now-card-drift.md, wiki/howto/status-line.md.
