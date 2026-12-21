# Lesson: an alarm key must not hold a number that moves while the alarm lasts (#1537)
Topics: workers deploy-and-services

The scorecard counts one watchdog alarm per key streak. check-office builds the key from the alarm line, so LOW-BUSY (percent), SLOW-DISPATCH (p95), LOW-SUPPLY (counts), HOST-BUSY (minutes, load) and MERGE STALLED (hours) made a new key at nearly every run: 587 alarms in a day from a handful of real problems. Same trap as #1368 (card lists), found a third time.

Check: when adding an alarm line to tools/worker-alarm with a number in it, add a LISTS rule in check-office.py and a "keep one streak" case in tests/test_check_office.sh.
