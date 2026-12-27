# Lesson: a mutation that drops a redundant check is not caught; mutate the thing the test relies on (#3500)
Topics: testing

Capping each read's timeout at the time left already ends a slow pass, so dropping the "budget used up" check changed nothing. The mutant that drops the deadline itself is caught. Try the first mutant, and if it survives, ask whether another line covers it.
