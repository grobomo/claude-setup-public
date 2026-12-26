# Lesson: a feed row needs a key a card title can name, or a cooldown cannot match it (#3346)
Topics: testing workers

Card #3346 (card NJ of #1728) adds a cooldown: a feed key named in a card title from the last 24 h is left out. That only works if the key is short, stable and readable text (`unit-backup.service`, `plan-6.1`, `dl-` + 8 hex of sha1), not a run id or a time. Match it as a whole token: `plan-6.1` must not match a title about `plan-6.10` (the same trap as B2 vs B21 in #2275); the test `test_cooldown_whole_key` pins it.

Second point: make every source a replaceable command (env `PLANNER_FEED_*_CMD`) and turn any failure into one `feed-error` row. Then a test needs only `cat FIXTURE`, and one broken source (gh down, no journal) never hides the other facts.
