# Lesson: a status post under an open ask must repeat the ask marker (#5007)
Topics: board-and-github workers

A daily job that calls `secretary say` on a card with an open ask is refused, and a job that exits 1 quietly stops for good. Read the open ask (`secretary open-ask`) and repeat its marker as the last line. Raise a pain on the second failure in a row, not only the first. A rule about what the user may be asked ("no server steps", #4137) needs a check on the text of the ask, not only on the code that posts it.

Check: tests/test_post_assign_progress.sh (open ask cases), tests/clock/test_jobs.py, tests/test_grade_worker_pr_howto_server.sh.
