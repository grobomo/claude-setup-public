# 0290: the pinned-card progress post runs as a clock job
<!-- Index: 0290: pinned progress post runs from the clock || RCA 0087 (#4270) -->
Topics: workers wiki-and-docs

Status: accepted 2026-12-30 (manager, on merge of PR 3833); was proposed 2026-12-30 (worker, card #4270; the manager accepts on merge).

## Context
[RCA 0087](../rca/0087-pinned-card-no-progress.md): the pinned card got no progress post. We need one short post a day.

## Options
- A: a clock user job (modules/clock/user-jobs.d), like post-daily-briefing (#2569). One script, one time, one timeout, no router code.
- B: a step inside the router tick. It runs every tick and needs its own once-a-day guard, and a router bug would stop the post too.

## Choice
A. The job runs at 10:15 Chicago, 15 minutes after the daily briefing so they do not share a slot. The marker file STATE_DIR/pinned-progress.last keeps it to one post a day, so a rerun is harmless.

## Why
The clock already runs daily jobs and logs their time (report-clock-job-times). The router is busy and its failure should not silence the report. Undo: delete the job file and its json.
