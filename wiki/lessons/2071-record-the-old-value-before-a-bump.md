# Lesson: record the value before a compare-and-set step, so a re-run can tell "I did it" from "someone else did" (#2071)
Topics: deploy-and-services shell-and-scripts

takeback resume bumps the epoch. A kill after the bump but before the state file is saved would bump again. Fix: save the epoch seen (N+1) first; on a re-run, a file at N+2 means our bump landed, any other value means someone else moved it, so stop.
