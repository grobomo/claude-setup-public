# Plan: measure the user's time on managing work (#139)
<!-- Index: Measure the user's time managing work (#139) || building -->

Status: done 2026-12-10 (all 4 steps built).

Goal: minutes per day the user spends managing Claude's work, trending
down = success. Later a selling point (time saved per day).

## What counts, and where it comes from
- Todo app: time the tab is visible and in use. The page sends a small
  "active" ping every 60 s while visible and touched in the last 2 min
  (Page Visibility API). Server sums pings per day. No content logged.
- gsu: each window's start and end (already in the gsu log dirs).
  Time = from gsu start to window close or last step.
- GitHub: the user's comments and reactions on the comms repo, counted
  per day (gh api). Count, not minutes: reading time is not visible.

## Output
- Daily line in the app header next to token usage: "You: 14 min
  today (app 9, gsu 5)". A 14-day chart on a stats page.
- Data stays private (state dir, mode 600). Public repo gets code and
  a sanitized example only.

## Steps
1. App pings + daily totals + tests (mutation on a copy). Built: /api/active, "you N min today" in the usage line.
2. gsu durations read from the log dirs (read-only, no gsu change). Built: "you N min today (app A, gsu G, R runs)". First real day: 3 runs, 1 min of run time. The time is in reading the plan before yes, which gsu does not log; the run count shows it.
3. GitHub activity counts. Built: ", N actions" from the secretary DB (user kinds only, no reminders; UTC times to local day).
4. Stats page with a 14-day chart. Built: /stats (tap the usage line), server-made SVG bars + table, no script.
