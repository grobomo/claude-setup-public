# Lesson: to find where a killed process hung, log each step's start before it runs, flushed, and its end with seconds after (#2809)
Topics: deploy-and-services shell-and-scripts

A unit killed by its timeout prints nothing after the kill, so a log of only results ("start operation timed out") cannot say which step hung. Print "start STEP" with flush=True before the step and "end STEP 1.23s" after it: the last start line with no end line is the hung step. The flush matters: stderr to a pipe may be buffered, and a killed process loses its buffer. Keep it opt-in where other tests count stderr lines (the user-jobs runner kept one pain line per run).
