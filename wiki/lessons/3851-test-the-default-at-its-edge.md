# Lesson: when a test leans on a default value, test both sides of its edge, so changing the default breaks the test (#3851)
Topics: testing

The old borrow test checked 14 and 16 min around a 15-min default. With the default at 8, 14 would borrow and the test would still claim "no borrow". Tests now sit at 7 and 8, right on the edge, and a mutation back to 15 fails B10.
