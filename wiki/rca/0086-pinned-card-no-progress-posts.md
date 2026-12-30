# RCA 0086: pinned card #1199 got no progress post for three days
<!-- Index: RCA 0086: pinned card no progress posts || pin pipeline reported only on pin cards and PRs (#4257, #1199) -->

## Symptom
No VPS setup progress post on #1199 since 2026-12-27 13:50 CST, while 31 pin-of-1199 cards closed and 91 sat in Verify. Four cards that are not about the VPS setup (#3590, #3612, #3638, #3771) carried the pin-of-1199 label, so the counts also mixed in other work.

## Why
1. The pin pipeline reports only on the pin cards and PRs themselves (card close, PR merge, "How to test" at merge). Nothing posts on the pinned card, and nothing checks that the pinned card shows progress. Lots of closed cards looked like progress, but the user reading #1199 saw silence.
2. The label was never checked against a topic. The assign-of-N label comes from the planner: route-cards-to-workers (the split step, the "(assign-of-N)" title tag or the `pin_of` JSON field, #3439, #3445) calls `tools/board add --label assign-of-N`. tools/board (`PIN_OF_RE`, ensure_label) made the label if missing and added it to any card. tools/pin-worker only creates the label (`gh label create`); it never puts it on a card. So a planner item on another topic got the label, and the pinned worker was routed to it.

## Fix (#4257)
- tools/post-assign-progress: one post a day on the pinned card (four counts, claim-gate checked, VPS topic only).
- tools/board add refuses a assign-of-N label when the card text matches none of the topic words in tools/assign-topics.conf.
- tests/test_assign_progress_post.sh covers both; a mutation (drop the topic check) fails it.

## Left open
The daily briefing clock job (modules/clock/user-jobs.d/post-daily-briefing) runs post-assign-progress 1199 once a day; the tool's own marker keeps it to one post a day. The four off-topic cards keep their label until someone removes it.
