# 0105: major updates: twice-daily digest, a Major level, outage push
<!-- Index: 0105 Major updates: digest, Major level, outage push -->

Status: accepted (card #1147; the user picked options 1 + 2 + 3 on 2026-12-17).

## Context
The user can't keep up with the activity in the app (#1147). Updates shows every outbox message: worker PRs, merges and card moves sit next to decisions and outages.

## Options
1. A twice-daily digest of major events only.
2. A "Major" level in Updates, routine items behind "All".
3. Phone push for outages and P0 only.
4. A 3-line status at the top of the app, rewritten every hour.

## Choice
1 + 2 + 3, built in that order (plans/major-updates-digest.md). "Major" is one deterministic rule table (no LLM): new decision records, outages and alarms, needs-you, shipped. The digest runs at 08:00 and 18:00 America/Chicago. Push reuses the notify hook of #249 and waits on the user's channel choice (ntfy or web push).

## Why
- One place to catch up, and Updates stops being noise; both reuse what exists (secretary, the feed).
- A shared rule table keeps the digest, the filter and the push consistent.
- Push only for outages keeps the phone quiet; the rate limit stops spam in a long outage.
- Option 4 overlaps with the digest; not built.
