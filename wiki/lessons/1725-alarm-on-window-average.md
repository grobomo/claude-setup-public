# Lesson: judge a noisy rate on a window average, and grep every fixture of a field before moving an alarm off it (#1725)
Topics: testing workers

- Merges per single hour ran 1, 5, 9, 5, 9, 12, 15 (wiki/reports/1420-merge-rate.md), so a ">= 10 every row" rule failed on any slow hour even at a fine daily rate. A 4 h count / 4 keeps the signal and drops the noise.
- Pointing the alarm at a new row field turned every test fixture without it into "no data": a third test (test_manager_off_acceptance_log.sh) broke that was not in the card's file list. Before switching a check to a new field, `grep -rl OLD_FIELD tests` and update every fixture.
- Old rows have no new field: they read as null (no data), not as the noisy old value, so the acceptance window must start after the deploy.
