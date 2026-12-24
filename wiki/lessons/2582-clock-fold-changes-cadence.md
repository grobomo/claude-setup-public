# Lesson: folding a fast timer into the clock slows it to the clock tick, so say so in the PR (#2582)
Topics: deploy-and-services

deadline-tick.timer ran every 3 min; the clock runs every 15 min (modules/clock/clock.timer, `OnCalendar=*:0/15`), so `"every": 1` means alerts can arrive up to 15 min late. Before a fold, compare the old timer's period with the clock's and name the change in the PR, so the manager can keep the timer instead if the delay matters.
