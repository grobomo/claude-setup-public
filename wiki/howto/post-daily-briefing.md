# How to post the daily briefing
<!-- Index: Post the daily briefing || tools/post-daily-briefing, per-project blocks, once a day (#2257, #2559) -->

`tools/post-daily-briefing` builds one short text and posts it
to the Daily briefing card with `tools/secretary say`.

## Sections
- Projects (#2559): one block per project. A project is an open
  card with no "(part of #N)" in its title; its children, their
  PRs and deadlines roll up into it. A block shows status
  (children Now, Queued, Verify, closed in 24 h), the next
  deadline (nearest future, any distance), the last deadline
  (latest past, any age; met, MISSED or unknown), problems (its
  open PRs with a failing check) and changes (its PRs merged in
  24 h). Shown when active in 24 h or an open deadline is ahead;
  others go on one "quiet:" line.
- Problems: failing runs on main, unsent pain signals, idle fleet.
- New lessons: wiki/lessons files added since the last post.
- Server changes: server changelog rows (24 h).
- Questions: Pending approval cards, open secretary asks.

Deadline sources: STATE_DIR/deadlines.json (tools/deadline; its
card field picks the project), the hub GET /deadlines when
HUB_SOCK is set (task_id card-N), and for #1728 the "Deadlines
at 2x" dates in wiki/plans/rebuild-master-plan.md (no done flag,
so shown as "unknown"). Card sources: tools/board list, gh issue
list (closed), gh pr list (merged, open).

A source that fails shows "(unavailable: why)"; the other
sections still print. Each section shows at most 6 lines.

## Use
```
B=tools/post-daily-briefing
$B --dry-run
$B --now 2026-12-20
$B
$B --force
```
Dry run prints only. `--now` fixes the clock. The plain call
posts once per day (STATE_DIR/daily-briefing.last holds the
date, written only after a good post). `--force` posts again.

## Check
Run `bash tests/test_post_daily_briefing.sh`. The timer that
calls it is a separate card.
