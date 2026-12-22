# Lesson: an early return for one title shape must not skip the work another shape needs (#2052)
Topics: board-and-github testing

hand-merge-pr returned at "(part of #M)" before the verify, so "#N ... (part of #M)" never moved card N. The router's sweep path already split the two shapes (#1760). When two merge paths share a rule, copy the whole rule, and test each title shape on each path.
