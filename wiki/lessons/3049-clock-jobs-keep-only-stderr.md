# Lesson: a clock job's failure reason must go to stderr, because the job log keeps only stderr (#3049)
Topics: clock
<!-- Index: Clock jobs keep only stderr || failure lines of a job tool go to stderr with the card number (#3049) -->

modules/clock/jobs.py keeps a job's stderr only. write-qa-notes printed its failure lines to stdout, so the log said "exit 1." with no reason. Rule: in a tool a clock job runs, every line that explains a non-zero exit goes to stderr and names what failed; a good run leaves stderr empty.
