# Lesson: a shadow input that is missing must write an invalid row, not return quietly (#3075)
Topics: general

A tick that skips in silence when its input file is gone looks the same as a tick with nothing to do, so the cutover gate can open on no data. Write one invalid row a day (keyed by day, so repeats add nothing) and print the reason to stderr. Test it by putting the silent return back: the no-file test must fail.
