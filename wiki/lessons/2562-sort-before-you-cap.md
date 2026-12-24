# Lesson: a list that gets capped must be sorted by what matters, and the cap must name what it cut (#2562)
Topics: board-and-github testing

The daily brief printed the first 20 project blocks in card-number order, so the newest project (#1728, with a deadline) was always the one cut, and "+N more" did not say which. Counting cards that only sat in Queued or Verify as "active" also filled the 20 slots with idle projects.

Rule: when output is truncated, sort first by urgency (deadline, then recent events), cap after the sort, and list the cut items by id so a reader can still find them. Test it with more items than the cap and one important item that sorts last by id.
