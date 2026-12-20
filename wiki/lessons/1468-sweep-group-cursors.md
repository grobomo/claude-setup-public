# Lesson: a capped loop over two groups needs a cursor and a reserved share per group (#1468)
Topics: board-and-github

Putting one group first in a budget-capped loop starves the other for good, and one shared cursor never moves while the first group eats the budget. Give each group its own cursor and interleave them (1 rest : 2 OK), so every tick touches both.
