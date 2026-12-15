# Lesson: after a loop step creates things, the tick's snapshot is stale (#556)

The router reads the board once per tick. The split step creates new cards, then the next step (start another split run) looked at the same snapshot, saw no `p0-of-N` cards, and started a second split at once. Tests caught it (SP6): the second run would have proposed the same sub-tasks again.

Rule: a step that changes what the next step reads must say so (a flag like `split_ended`), and the next step waits one tick. Cheaper than refreshing the snapshot, and the limits (open cards at most the workers) stay true.

Also: a new kind of run (split) got its own table and process name (`route-split-N`) instead of a magic card number in `routes`. The `routes` table assumes a card, a branch and a PR; a run without them would have needed exceptions everywhere (failure count, PR lookup, review).

Check: `bash tests/test_route_cards_to_workers.sh` (SP6, SP17, SP21).
