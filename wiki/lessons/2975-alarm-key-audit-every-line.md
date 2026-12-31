# Lesson: when an alarm count is over limit again, audit every worker-alarm line for moving text, not just the last one found (#2975)
Topics: workers deploy-and-services

#1537 and #2665 each fixed the alarm lines seen in that day's log; the scorecard went over again (29 alarms, 210 min longest) because other lines still carried moving text: the tail joined to ALL IDLE, "last run N min ago" in ROUTER DEAD, the step names in ROUTER ERRORS, the worker names in a LOW-BUSY fleet line. Each change of text is a new key, so a new alarm.

Check: list every alarm text in tools/worker-alarm, and for each one ask "does anything in it change while the fault lasts?". Add a LISTS rule and a "keep one streak" case in modules/claude/office-watchdog/tests/test_check_office.sh.
