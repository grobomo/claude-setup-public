# Lesson: a "since last time" report needs its own last-run stamp, not a fixed 24h window (#2291)
Topics: shell-and-scripts testing

A fixed 24h window repeats items when a briefing is late or forced, and drops them when a day is missed. Store the epoch of the last good post (daily-briefing.since) and read from it; fall back to 24h with no stamp. Also reject unknown args with usage and exit 2: a typo like --help must never post.

Check: tests/test_post_daily_briefing.sh (lessons window cases, arg cases).
