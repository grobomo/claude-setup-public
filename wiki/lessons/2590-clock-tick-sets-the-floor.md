# Lesson: a job folded into the clock runs at the clock's tick at best, so a faster old timer slows down, and the docs and cost numbers must say so (#2590)
Topics: deploy-and-services testing

task-line-writer ran every 5 min on its own timer. The clock user jobs tick once per cleanups run (15 min), so `every: 1` is the fastest it can go. The card asked for 5 min; that is not possible here. Check the tick before you copy a cadence, then fix every place that quotes the old one (README cost: 288 to 96 calls a day, the script's docstring, the install test). Also check a job's own guards still make sense at the new cadence: the writer skips when the transcript is idle over 15 min, which still fits a 15 min tick.
