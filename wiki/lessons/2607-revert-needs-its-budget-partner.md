# Lesson: revert a limit raise together with the change that needed it, then rerun the budget test (#2607)
Topics: testing

PR #2295 raised the clock-user-jobs line to 25m because snap-live-app went from 300 to 400 s. Reverting only the line made test_real_dir_fits fail (965 s > 900 s); reverting both gives 840 s. A follow-up that removes "unrelated" parts must check which parts lean on each other.
