# Lesson: a cache refresh that "succeeded" can still be worse than the old copy; compare before replacing (#390)

The wake script replaced board-snapshot.txt whenever `tools/board list` exited 0. On 2026-12-14 one such run printed every card without its trailing tags (`{worker-ok}`, `{blocked}`, `{claudeN}`). The exit code was fine, so the tagless file replaced the tagged one, and the Stop hook made the manager take worker and blocked cards. Only two writers touch the file: `snapshot_set` rewrites one line and copies the rest, so only the full list can strip tags from every line.

Fix: if the old snapshot has tags and the new list has none, keep the old file, log it, and do not stamp it, so the next tick retries. The guard has a limit (4 x SNAP_MAX_MIN, 60 min): after that a tagless list is accepted, because a board can really lose its last tag. Without the limit, the tags could go stale forever and hide manager cards with no warning. Tests 2f-2h in test_wake_idle_claude.sh.

Check: when a job overwrites a cache, ask "what does a degraded but exit-0 answer look like?" (empty, missing a field, half the rows). Reject the obvious shape of that answer, and put a time limit on keeping the old copy so it cannot go stale forever.
