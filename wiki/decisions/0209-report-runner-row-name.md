# 0209: Report runner rows: a fixed name and a per-job result list (#2864)
<!-- Index: 0209 Report runner row name and jobs list || accepted, part of #1728 -->
Topics: monitoring comms-app

Status: accepted 2026-12-24 (card BS of the #1728 plan). Follows #2853, which labelled each run "report jobs: A, B".

## Context
`weekly-report.service` runs every hour (run-weekly-report.py) and starts whichever report jobs are due: the hourly usage report, weekly digests. In the Scheduled tasks list its rows said "report jobs: A, B": a name that changed every run and still hid whether each job passed. The unit name "weekly-report" is also misleading, since it runs hourly.

## Options
1. Rename the unit (and timer) to match what it does.
2. Keep the unit; give its rows a fixed clear name, and put the job names and results in a structured field.
3. Keep the "report jobs: A, B" label and add results into the text.

## Choice
Option 2. Rows read "Report jobs (hourly and weekly)", or "Report jobs (none due)" for a run that started no job. Each run of that unit gets `jobs`: `[{name, result, exit}]` in run order, parsed from the runner's own lines "NAME: start", "NAME: ok", "NAME: FAIL exit N". result is ok, failed or running (a start with no result line yet); exit is N (0 for ok) or null while running. It is in `list-scheduled-jobs.py --json` history rows and `api/sched-runs`. Other units get no `jobs` field.

## Why
- The unit name stays: renaming a deployed unit and timer means a migration on every host (stop the old timer, enable the new one, keep its Persistent stamp), and the journal history under the old name would drop out of the 2-week view. A display name gives the user the clear wording without that risk.
- A list, not text: the page (a later card) can show each job's result without parsing a string, and a failure is a field, not a word to grep.
- Parsing the runner's existing stdout needs no change to the runner.
