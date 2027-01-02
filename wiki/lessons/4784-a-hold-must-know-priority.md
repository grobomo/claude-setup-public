# Lesson: a "wait for the other card" rule must check the other card's priority, or urgent work waits on slow work (#4784)
Topics: workers

A hold or lock between cards is a priority inversion waiting to happen: #4247 let any open card hold a P0 key, so P0 supply sat behind a blocked low-priority card. Give the holder check the priority set (here `--p0`) and test the mixed case (urgent key + low card) next to the plain case.
