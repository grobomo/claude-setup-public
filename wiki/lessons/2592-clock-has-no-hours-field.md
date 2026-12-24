# Lesson: the clock manifest has no hours list, so "00/6:00" becomes every 24 ticks (#2592)
Topics: clock

jobs.py knows `every` (ticks) and `at` (once a day), not "hours 0,6,12,18". A 6 h timer becomes `every: 24` (24 x 15 min), counted from the tick counter, not the wall clock: runs are 6 h apart but not pinned to 00/06/12/18, and a missed run is not made up (the old timer was Persistent). Fine for a review queue; say it in the PR.
