# Lesson: run-local-tests shows only FAIL lines of a failing suite, so start every detail line with FAIL (#4852)
Topics: testing ci

A lint that prints a "FAIL ..." header and then bare hit lines looks fine when run by hand, but in CI the runner drops the bare lines and the log says nothing useful (RCA 0208). Prefix each detail line ("FAIL hit: FILE:LINE:TEXT") and use grep -H so a one-file scan still names the file.
