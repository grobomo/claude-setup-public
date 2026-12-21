# Lesson: a merge rule that reads PR titles needs one test per title shape, or a new shape slips through (#1756)
Topics: board-and-github testing

#1760 taught the merge sweep "(part of #N)" but not "(PR n of m)", so #1754 went to Verify after PR 1 of 2. A table of titles -> expected partial/full in one unit test makes each new shape one line to add, and a `<` -> `<=` mutation shows the n == m edge is pinned.
