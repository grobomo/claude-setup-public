# Lesson: when lending a reserved worker's queue, keep a reserve and test it with more borrowers than spare cards (#3747)
Topics: board-and-github

A keep-count rule ("leave at least K cards for the owner") only shows in a test when more idle borrowers exist than spare cards. With one borrower the run starts one card anyway, so deleting the keep count passes. tests/test_route_p0_overflow.sh uses three standby workers and three pin cards so the mutation `spare > 0` fails case O1. Also record such a lent run where the P0 stop pass reads it (p0-borrow.json), or the next tick stops it.
