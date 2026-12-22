# Lesson: a stamp written before a once-a-day job turns one GitHub blip into a lost day, so a temp failure must clear the stamp, with a cap (#2207)
Topics: ci reliability

The ci-health runner writes the stamp before the run so a broken job does not retry every 5 min. For a number-period job that is fine: the next slot is minutes away. For an "@HH:MM" job the next slot is tomorrow, so a single HTTP 502 skipped the daily report. Fix: the tool exits 75 (TEMPFAIL) only for blips (HTTP 5xx, timeout, connection errors), and the runner removes the daily job's stamp on 75, at most 6 runs a day (count kept next to the stamp). Auth and 4xx errors still exit 1 and wait, because a retry cannot fix them.
