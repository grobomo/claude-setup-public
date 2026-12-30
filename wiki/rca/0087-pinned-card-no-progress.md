# RCA: assign card #1199 got no progress post for days (#4270)
<!-- Index: RCA: assign card gets no progress posts || #4270, part of #1728 -->
Topics: workers wiki-and-docs

## Symptom
The assign card #1199 (VPS setup) got no progress post after 2026-12-27 13:50 CST. In that time 31 assign-of-1199 cards closed and 91 sat in Verify (figures from the card, read 2026-12-30). The user, who reads the assign card on a phone, saw no sign of the work.

## Cause chain (5 whys)
1. No post. Why: nothing posts to the assign card on a schedule. A grep of tools/ finds no poster that names it; the last post was a one-off.
2. Why one-off: the pin pipeline (assign cards, worker PRs, the merge sweep) reports on the assign cards and their PRs, each on its own card. Nothing adds the cards up for the parent.
3. Why that was left out: the assign card was treated as a label holder (it groups work), not as a place the user reads. Each worker post is correct, and none is meant for the parent.
4. Why a daily briefing did not cover it: tools/post-daily-briefing is one block per project for the whole fleet; it names no per-pin counts.
5. Why nothing caught it: no check says "an assign card with open work shows a post newer than 24 h". The gap was visible only to a person who opened the card.

## Fix
- tools/post-assign-progress: one short post a day on the assign card: cards closed and open, Verify count, PRs merged in 24 h, next Queued card, steps waiting on approval. VPS setup cards only (assign-of-N label, title matches "VPS"). The text goes through the claim gate (Evidence: the assign card), then `secretary say`. A marker file allows one post a day; a failed post leaves no marker and is retried.
- Test: tests/test_post_assign_progress.sh (stubbed board, gh, secretary). Mutation: dropping the marker fails the once-a-day checks; dropping the VPS filter fails the counts.
- Run by a clock job (modules/clock/user-jobs.d/post-assign-progress, 10:15 Chicago), see [decision 0290](../decisions/0290-pinned-progress-by-clock-job.md).

## Still open
- A check that flags an assign card with no post for 24 h would catch a stopped job. The marker file is its input; a follow-up card can read it in the health checks.
- The real check-claims run on this text was not exercised offline (the test turns it off); the first live post shows whether it accepts a counts-only post.
