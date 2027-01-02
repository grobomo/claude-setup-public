# Lesson: a label rule that runs at filing time also needs a sweep and a lint, or old cards stay unranked (#5107)
Topics: board-and-github testing
<!-- Index: Lesson 5107: the open-card sweep applies the full user_labels() set to user key cards, and board lint flags gaps -->

#4960 labelled only new user key cards P1. Sixteen older ones stayed at
board priority 3 behind 74 other cards for hours. Fix pattern: (1) the
sweep drives from the object (each open user key card) and adds every
label the rule wants that is missing, (2) `board lint` reports the same
gap so it is seen, (3) the test runs the sweep twice (second changes
nothing) and mutates the gap check to prove the test catches it.
This is the 5th key of "a label rule fixes new cards only": add the
sweep and lint in the same PR as the filing rule, not after.
