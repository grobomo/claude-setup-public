# Lesson: a filter that silently skips work needs an alarm (#343)

The router picks cards by priority, but only among cards labelled worker-ok. Three P1 cards had no label, so workers took P3 cards while the P1s sat in Queued. Nothing said so: a skip by filter looks the same as "nothing to do" (#341).

Pattern: wherever a rule skips items (a label, a state, an owner), also print or flag the skipped ones that matter most, and let the person who can fix it be blocked by them. Here: one output line per skipped P0-P2 card, and a heartbeat key the manager's Stop hook reads.

Gotcha: "older than 10 min" needs a first-seen time the board does not give. The router keeps its own (untriaged-seen.json), not written on --dry-run.

Gotcha: the hook suite fails on 37 unrelated tests inside a `claude -p` run (the hook skips headless runs). Run it detached (`setsid`) to get a true result.

Check: `bash tests/test_route_cards_to_workers.sh` (Y1-Y6) and the hook tests 5u1-5u5.
