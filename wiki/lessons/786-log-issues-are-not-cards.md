# Lesson: an automatic job that posts to a log issue must survive an open ask, and other automation must leave log issues alone (#786)

The daily reflection posts to a pinned log issue. qa-backfill saw that issue in Verify and put a "How to test" ask on it. The secretary then refused the reflection comment ("would hide the open question") and the run failed with exit 2, until someone reposted by hand.

Two fixes: the poster repeats the open ask marker as its last line and retries once (the secretary's own advice); qa-backfill and qa-close skip the issues named in the reflection env file (REFLECTION_ISSUE, SIGNALS_ISSUE), since a log issue is not a card.

**Lesson:** when a bot writes to an issue another bot also writes to, list the shared issues in one place and make every sweeper skip them. Handle a known refusal narrowly (match its text, retry once); keep the alert for any other refusal.

Check: `sh modules/claude/daily-reflection/tests/test_post_daily_reflection.sh` and `bash tests/test_board.sh` (LG1-LG3).
