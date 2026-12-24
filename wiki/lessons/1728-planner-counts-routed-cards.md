# Lesson: the planner must count supply the way the router does: a routed card is taken (#2731)
Topics: workers wiki-and-docs
<!-- Index: Lesson: the planner counts supply as the router does (#2731) -->

The planner called a Queued p0 card startable even when the router had already routed it (a routes row), so it said "not starved" while workers sat in p0-standby. Two copies of one rule had drifted (part of #1728; the parent rule had drifted the same way before, #2709).

Fix: the rule lives once in `worker_card.split_supply` (open, Queued, p0-of-N, not manager, not blocked, not routed, not a parent); the router split and `start-planner-run` both call it. The planner reads the router heartbeat (routes and p0-standby workers) and is starved when supply < standby + `SPLIT_SPARE` (also in worker_card). A heartbeat that is missing or older than 15 min keeps the old rule and says so in the output.

Check: `python3 -I tests/runner/test_planner_run.py`; drop the routes check in `split_supply` with `tools/run-mutation` and the routed-card test fails. A test that copies the router into a temp dir needs worker_card.py (lesson 1326); this change adds no new file, so none needed an update.
