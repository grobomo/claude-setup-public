# Lesson: cap what can flood (cards written), not the runs that write them (#1593)
Topics: workers

A run cap (3 split runs per 2 h, ADR 0128) both starved a long P0 and still let one run write many cards. Counting the cards each run actually wrote (a `made` column) and capping those per rolling hour limits the real risk, a flooded board, and lets small runs go on. Count a running job by its maximum (its k) so two ticks cannot both pass the cap before the first one writes.
