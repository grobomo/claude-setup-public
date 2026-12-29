# Lesson: route every router line that names a card and worker through one helper, so an audit log cannot miss one (#3892)
Topics: router
<!-- Index: Lesson 3892: one print helper feeds the router decision log || #3892 -->

The router printed 45 `#{card} {worker}:` lines inline, so a JSON record
for each would have meant 45 copies of the same code. They now call
`say()`, which prints the same line and appends one record to
`STATE/router-decisions.jsonl`. Only choices (start, stop, hold) are
recorded, not status chatter, and the file is pruned only when its first
line is older than 7 days (an append otherwise), so a busy tick does not
rewrite it. A guard case in `tests/test_router_decisions_log.sh` fails
if an inline `#{card} {worker}:` print comes back.
