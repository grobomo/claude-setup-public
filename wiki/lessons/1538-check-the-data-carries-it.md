# Lesson: before a rule that needs counts, check the stored row still has them (#1538)
Topics: workers testing

The card asked to label idle time "merge-backlog" when H (card has an open PR) outnumbers the other blocked-card letters. The router's tick rows (route-cards-to-workers, router-worker-ticks.jsonl) keep only the letters ("B,C,H"), not the counts: the counts are dropped when the row is written. A rule on counts can then never fire on live data, though a fixture with counts passes.

What to do: read the writer of the data, not only the reader. Here measure-worker-busy accepts counts ({"H": 48} or "H:48,G:20") and keeps the old label for plain letters (no guess); the router must write the counts in a follow-up for the label to show up live.
