# Lesson: a "top N" test input must win its rank, or ties hide it (#2398)
Topics: testing

A test for the 38 column cut passed even with the cut removed: the long detail tied at x1 with another one, and `Counter.most_common` keeps insertion order on ties, so the long line was never printed. Mutating the cut (tools/run-mutation) showed it. Rule: make the input a check depends on rank clearly (more counts, or first in the log), then mutate to prove the check sees it.
