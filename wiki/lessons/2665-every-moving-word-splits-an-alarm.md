# Lesson: any word that changes while a fault lasts splits one alarm into many (#2665)
Topics: workers

The watchdog key is the alarm line. OLD PR (reason, ESCALATE), DISK (percent) and RETIRED-KEY (count, names) change text while the fault stays, so each change counted as a new alarm in the scorecard (44 "worker" alarms, limit 30 min on the longest). Checklist for a new alarm line: run it twice with a changed number, cause or list and see if the key stays; add the strip rule to LISTS in check-office.py and a streak-2 test. Same family as #1537, #1368.
