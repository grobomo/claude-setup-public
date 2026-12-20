# 0145: a p0-standby worker adopts its approved, conflicting orphan PR
<!-- Index: 0145 A p0-standby worker adopts its approved, conflicting orphan PR -->
Topics: workers

Status: accepted, 2026-12-20 (card #1649, part of P0 #1420). Extends [0126](0126-p0-standby-rebases.md), which covers routed PRs only.

Context: approved PRs (an .ok on the head) whose card has no route row sat CONFLICTING under P0. The merge sweep logged "conflict, no route" every tick, the merge backlog grew, and their own workers idled in p0-standby (#1649 evidence: PR 1101, PR 1175).

Options:
1. Wait for the manager to unhold or close each card (today; slow).
2. Any standby worker rebases any worker's PR (more reach, but it rebases a branch another worker owns).
3. A standby worker adopts its OWN orphan PR when it is approved, conflicting, and its card is Queued with worker-ok: one rebase-only fix run, route row added.

Choice: 3. It reuses the #1542 orphan path (tools/route-cards-to-workers, orphan_sendback), so the route row and the normal review/fix flow follow. Oldest PR first, one per worker per tick (the path returns after the first start). Red-check fixes and unapproved PRs stay held; a startable P0 card wins, because the path runs only when the worker has no P0 card.

Why: both PRs in the evidence belong to the workers that sat idle, so own-PR covers the real case with no new ownership rules. Log line: "adopt under P0: conflict rebase only (#1649)".
