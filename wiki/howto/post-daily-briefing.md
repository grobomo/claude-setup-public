# How to post the daily briefing
<!-- Index: Post the daily briefing || tools/post-daily-briefing, five sections, once a day (#2257) -->

`tools/post-daily-briefing` builds one short text and posts it
to the Daily briefing card with `tools/secretary say`.

## Sections
- Deadlines: open ones due in 48 h, or passed in 24 h
  (STATE_DIR/deadlines.json, see tools/deadline).
- Problems: failing runs on main, unsent pain signals.
- New lessons: wiki/lessons files added in 24 h.
- Changes: merged PRs, server changelog rows (24 h).
- Questions: Pending approval cards, open secretary asks.

A source that fails shows "(unavailable: why)"; the other
sections still print. Each section shows at most 6 lines.

## Use
```
tools/post-daily-briefing --dry-run
tools/post-daily-briefing --now 2026-12-20
tools/post-daily-briefing
tools/post-daily-briefing --force
```
Dry run prints only. `--now` fixes the clock. The plain call
posts once per day (STATE_DIR/daily-briefing.last holds the
date, written only after a good post). `--force` posts again.

## Check
Run `bash tests/test_post_daily_briefing.sh`. The timer that
calls it is a separate card.
