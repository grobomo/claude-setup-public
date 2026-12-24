# Lesson: a folded job runs no faster than the clock tick, so read the tick rate before picking "every" (#2581)
Topics: clock

The card said "every 2 or 3" for a 5 min timer, but user-jobs.d ticks once per cleanups run (15 min), so `every: 1` is already the finest. Check the README of the dir, not the card's guess.
