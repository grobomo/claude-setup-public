# 0213 Fast lane budget rule: launcher-only for new jobs (#2966)
<!-- Index: 0213 fast lane budget rule || accepted -->
Topics: deploy-and-services

Status: accepted 2026-12-25. Adds a rule on top of 0198 and 0203; neither is edited or superseded. Part of #1728 (card CZ). Plan: wiki/plans/clock-fast-lane-budget.md.

## Context
The budget test prints `budget: 16 jobs, sum 790s, /4 + max 160s = 357.5s, limit 360s`. Only one more 10 s launcher fits. 0198 set the lane cap (5m), 0203 raised it to 6m and rejected a third lane.

## Options
- Raise the cap again (rejected as the rule: moves the wall, grows the worst gap).
- Per-job cap with an allowlist (rejected: the allowlist is the cost).
- Launcher-only for new jobs, grandfather the old ones, convert them when the estimate passes 90 percent of the limit (chosen).
- Split by list order (rejected, same reason as 0203's third lane).
- Count real run times instead of timeouts (rejected for now: no data, weaker guard).

## Choice
New fast-lane jobs have timeout <= 10 s and start long work as a transient unit (0203 pattern). The budget test will refuse a longer timeout outside a named GRANDFATHERED list. At 90 percent of the limit (324 s) the next card converts one grandfathered job (route-now first, since it sets max; then deadline-tick, secretary, task-line-writer). The trigger has already fired, so conversions come before any new job. A launcher skips when its unit still runs, and records its result in a JOB.last file (see the plan's review answers). A cap raise stays a last resort with its own decision.

## Why
It keeps the 6m cap and the lane order, adds no new lane, and the cost of a job becomes about 2.5 s instead of its old timeout/4. Code is left to later cards.

Sources:
- wiki/plans/clock-fast-lane-budget.md (research and review answers)
- 0198, 0203, #2641, #1728
- systemd-run(1): https://man7.org/linux/man-pages/man1/systemd-run.1.html
