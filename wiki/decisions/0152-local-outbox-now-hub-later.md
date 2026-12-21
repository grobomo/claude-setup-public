# 0152: the outbox is a local file store now, and moves into the hub later
<!-- Index: 0152 Outbox: local files now, hub later (#1770) -->
Topics: workers

Status: accepted, 2026-12-21 (card #1770; decision 5 on #1728; plan wiki/plans/rebuild-phase-4.md step 12, open question 4).

Context: a retried run must not post a GitHub write twice (RCA 0003). The master plan puts the outbox in the hub; the hub is not on the live path until Phase 5.

Options:
1. Build the outbox in the hub now. Blocks on the hub contract; Phase 4 needs only the stub.
2. A local outbox now (one JSON file per key under a directory), moved into the hub in Phase 5 when replies cut over.
3. No outbox, rely on the model not to retry. This is what RCA 0003 was.

Choice: 2. `modules/runner/outbox.py`: key = task id + step name; intent written (fsync, atomic rename) before the post, marked sent after; a retry with an unsent intent asks GitHub (lookup of a body carrying the key as a hidden marker) before it posts; if the lookup fails it does not post. So every kill point posts at most once, and a retried step posts once.

Why: the interface (send(dir, task, step, text, post, lookup)) is the same shape a hub table would have, so Phase 5 swaps the storage and keeps the callers. Cost: a post that succeeds but whose comment GitHub cannot show back (lookup false) and is killed before the mark could post twice; the marker makes that window only GitHub's read lag. Accepted.
