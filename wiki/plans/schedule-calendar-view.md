# Plan: schedule as a calendar view (#237)

Status: reviewed 2026-12-12 by a fresh subagent (findings folded in below). Steps 0-1 built 2026-12-14 (#502): `--json` has raw specs and expanded `runs`, and the v1 rows use them. Step 2 built 2026-12-15 (#508): rows views 5 min to 72 h at `/schedule?view=&from=`, view bar, prev/now/next, repeats strip, quiet rows, "+N more", FAILED label; old `?v=&p=` links still work. Step 3 data built 2026-12-15 (#510): `--json` has per-job `history` and `gaps` from one journal read per scope; display comes with step 4. Step 4 built 2026-12-15 (#515): week (7 day columns x 24 hour rows), month (Monday-first calendar), year (12 month cells) at `view=week|month|year`; a cell shows its run count and links to the rows view starting at that cell (hour -> 1h, day -> 24h, month -> month). Month and year are calendar-aligned (a window is one month / one year).

Update 2026-12-13: a simple v1 is built (`/schedule?v=VIEW&p=PAGE`). It covers all ten views as rows, but projects runs as next + k*period from the existing job list, with no step 0 (raw specs) and no systemd-analyze. Not built yet: the repeats strip, quiet-row collapsing, "approx" marks, past runs, and grid layouts. Known error: the projection drifts one hour across a DST change and shows odd-calendar jobs (`at ...`) only once. Steps 0-4 below still apply and replace the v1 internals.

The user, #237: "Schedule should be a calendar view, like an outlook calendar", with scrollable views of 5 min, 30 min, hourly, 6 h, 12 h, 24 h, 72 h, weekly, monthly and yearly, "showing what triggers each minute".

## Today
`/schedule` in the todo app (modules/comms-app/serve-comms-app.py, `schedule_page`) is a list grouped by period (FAILED first). It gets its data from `modules/monitoring/scheduled-jobs/list-scheduled-jobs.py --json`: 26 jobs, each with its period, last run, next run and result. It does not answer "what runs at 03:00?" or "what ran just before that failure?".

## Prior art (rule 7)
- Tools: [schedviz](https://pypi.org/project/schedviz/) draws crontabs and systemd timers on one 24 h or 7 day strip and flags collisions (terminal). [Sentry Crons timeline](https://sentry.io/changelog/2023-6-21-new-crons-timeline-view) and the [Magento scheduler timeline](https://github.com/phpro/phpro-mage2-module-scheduler) show runs as rows on a time axis, colored by result. [Cron calendar](https://softwaretesttips.com/tools/utilities/cron-calendar) and [crontab calendar generator](https://backreference.org/2012/07/07/crontab-calendar-generator/) expand one expression onto a month grid.
- GitHub search: [systemd-timer-manager](https://github.com/cwhit-io/systemd-timer-manager) (Cockpit) is a table, not a calendar. I found no ready systemd calendar view to reuse, and the page is small, so I'll build it in the app (no new dependency).
- Reddit (community opinion, quarantined summary): nothing on calendar views. In r/sysadmin the pain is jobs that [silently stop running](https://reddit.com/r/sysadmin/comments/1vm8tto/how_do_you_get_alerted_when_a_cron_job_simply/). So past runs show their result, and a missed run is marked.
- Stack Exchange: found nothing specific.

## Design
1. Run times, from the server (review: server-rendered `/schedule?view=V&from=T`, no JSON endpoint). It computes the runs in that window: `[{job, at, kind: past|next, result}]`.
   - Calendar timers: `systemd-analyze calendar --base-time=FROM --iterations=N EXPR`, which is exact (checked on this server). Monotonic timers (every N after the last run): `next + k*secs`.
   - Past: the last run per job from the job list (v1). Older runs need the journal, which comes in step 4.
   - Cost cap: a job that runs more often than the view's slot is not expanded; it is sent once as `repeats` (see 3). This caps the answer to a few hundred runs in every view. Results are cached for 30 s, like `schedule_data`.
2. Views = zoom levels, one page. The slot size grows with the view:

```
view   slot    layout
5 min  1 min   rows
30 min 1 min   rows
1 h    5 min   rows
6 h    15 min  rows
12 h   30 min  rows
24 h   1 h     rows
72 h   3 h     rows
week   1 day   7 rows x hours
month  1 day   grid, count/day
year   1 month 12 mini-months
```

   Rows are Outlook's "day view" turned to fit the phone: one row per slot, time on the left, job chips on the right. Week, month and year switch to grids with a count per cell; tap a cell to zoom into that day.
3. Frequent jobs don't flood. A job that runs every slot or more often appears once in a sticky "repeats" strip at the top ("every 1 min: heartbeat, secretary"), not in every row.
4. Past runs and failures. A failed last run is red, and it stays red in the strip. Later: one `journalctl -u UNIT --output=json` read per window for past runs, marking a gap where a run was due but did not happen (the Reddit pain point).
5. Navigation. A row of view buttons (44 px taps, ux-principles) plus prev/now/next. The list grows downward and says where it ends ("end of 6 h window, next ->"). Today's list view stays one tap away ("list").
6. Times in America/Chicago, labelled CST/CDT (memory rule).

## Review findings (2026-12-12)
- The job JSON has only a period label, not the OnCalendar text. New step 0: list-scheduled-jobs.py also emits each timer's raw specs (every OnCalendar line, monotonic specs, Persistent, RandomizedDelaySec, AccuracySec). Key jobs by (scope, job), since two jobs share a name across scopes.
- Monotonic timers: OnUnitActiveSec/OnUnitInactiveSec project as next + k*secs, marked "approx" (they drift with run length). OnBootSec/OnStartupSec/OnActiveSec run once per boot: show only their next run, if any. Jobs with no next run (inactive) are listed under "not scheduled".
- A timer with jitter (RandomizedDelaySec, or AccuracySec over the slot size) is marked "approx" with a text cue, not color alone. Persistent catch-up runs after downtime are not "missed".
- Time zone: slot math in America/Chicago with zoneinfo; day, month and year views use calendar arithmetic (DST days are 23 h or 25 h).
- Cost: expand each job once per 30 s over a fixed horizon (simple patterns in Python, systemd-analyze only for the rest, with a timeout), then cut windows from that cache. A lock stops duplicate refreshes.
- Input: `view` from an allowlist; `from` an int epoch, clamped; argv lists only; EXPR passed as `--base-time=X` plus the spec after `--`. Errors to the page are generic; details go to the log.
- No JS: views are plain links (`/schedule?view=6h&from=T`), server-rendered, so the CSP stays as is and a refresh keeps the position. Same access as `/schedule` (read-only GET).
- Minute views: in the 5 min and 30 min views, jobs that run every 1-2 min are expanded into rows (that is what "what triggers each minute" means); the repeats strip applies from the 1 h view up. Empty slots collapse to one "quiet HH:MM-HH:MM" row. Dense rows show 3 chips plus "+N more"; a chip links to that job's details.
- Past: journal history moves up to step 3 (before the grids), so past windows are not empty. "Scrollable" = prev/next links, plus the rows view scrolls; ask the user on #237 whether that is enough.
- Tests add: a real systemd-analyze run (skipped if absent) across the DST dates 2027-03-14 and 2027-11-07; Persistent; jitter; duplicate names; no next run; several OnCalendar lines; bad `from` (-1, abc, huge).

## Steps
0. list-scheduled-jobs.py: raw timer specs in `--json` (keys above). Tests + mutation check.
1. Run expansion: horizon cache, approx marks, once-per-boot, input checks. Tests per the findings list.
2. Rows views 5 min to 72 h as `/schedule?view=&from=`: view bar, prev/now/next links, repeats strip, quiet rows, "+N more", failed shown in red plus a text label. Tests + phone screenshots.
3. Journal history: one `journalctl --since -o json` read per scope, capped; past results; gaps where a run was due and missing (not for Persistent catch-ups).
4. Grid views: week, month, year; tap a cell to zoom.
5. Ship each step; screenshots on #237; ask the user to try.

## Open questions (my calls unless the review objects)
- Rows, not true Outlook columns: a 38-column-wide phone fits one column of time. Decided: rows; the week view is the only multi-column one.
- Start time of a view: "now" rounded down to the slot, so the current slot is the first row.
