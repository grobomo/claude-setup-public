# Lesson: run a daily job on the first tick at or after its time, with a per-day stamp, never on an exact time match (#2523)
Topics: deploy-and-services testing

A clock job that must run "at 10:00" must not wait for a tick that lands exactly on 10:00: a slow or missed tick would skip the whole day. Instead test "local time >= HH:MM and the stamp file does not hold today's date", and write the stamp after the run (also after a failure, so a broken job does not retry on every tick). Compute "today" in the job's own zone: 05:00 UTC on 24 Dec is still 23 Dec in Chicago. Let the runner take `now` as a parameter so tests can walk through a day without sleeping.

How to check: `python3 -I tests/clock/test_jobs.py`; a mutation that drops the stamp check makes test_daily_at fail.
