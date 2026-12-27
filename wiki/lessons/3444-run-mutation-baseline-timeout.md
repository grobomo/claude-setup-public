# Lesson: when tools/run-mutation reports "tests fail without the mutation (rc 137)", the baseline hit its time limit, so mutate by hand (sed, run, restore) (#3444)
Topics: testing

tests/test_board.sh runs over the run-mutation limit on a busy host: the baseline is Killed (rc 137) and the tool refuses to judge. Apply the mutation with sed, run the test in the foreground, and restore the line; check the restore with grep.
