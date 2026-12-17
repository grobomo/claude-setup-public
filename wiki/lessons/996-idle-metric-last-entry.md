# Lesson: a pair-based time metric must not count the last entry, which has no partner (#996)

The idle metric adds the gap between back-to-back router-history entries. The existing beat reader (`_beats`) lets the last beat run until "now", which is right for state shares but would inflate an idle count by up to the cap on every report. A separate small function (`empty_queue_idle`) counts pairs only, and a test pins that the final entry adds 0.

Source: #996, wiki/plans/auto-refill-queue.md phase 6.
