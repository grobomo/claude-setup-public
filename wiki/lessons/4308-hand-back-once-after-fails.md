# Lesson: an automatic stop needs an automatic, bounded way back, or it waits on a busy human (#4308)
Topics: board-and-github

Failure 2 of 2 sent cards to the manager forever; host faults made 5 P0 cards wait 40 h. A once-only, timed handback (one table row with a done flag) keeps the stop for real card faults and ends the wait for host faults. Test the "once" with a mutation that drops the done flag.
