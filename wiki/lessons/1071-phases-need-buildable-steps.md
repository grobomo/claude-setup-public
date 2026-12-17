# Lesson: a plan feeds workers only through "## Phases", and only buildable steps belong in it (#1071)

The planner reads the numbered list under "## Phases". Leave out steps that need gsu, a deploy tap or the user, and say so in one line, so the list never hands a worker a job it must flag. Check a list by calling `candidate()` from refill-backlog-from-plans.py on the file: it must name the first unbuilt step.
