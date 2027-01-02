# RCA: a merge conflict shared the fix cap meant for red CI (#4676)
<!-- Index: RCA: a conflict shared the fix cap || fixed in #4676, part of #1728 -->

Found: 2026-12-31, planner draft dl-c7a962f1. Part of #1728. Source: the card text of #4676 (not a live replay).

## Symptom
- PR 3603 logged "has a conflict, not merged; fix cap hit and rebases used" 314 times, from 2026-12-29 02:53 to 2026-12-30 04:56, and merged about 27 h after the first line.
- 29 PRs hit the same line.
- The line says "no more runs unless a new changes review". The only way out was a manager changes review, but workers never wait on the manager (#302).

## 5 whys
1. Why did the PR sit for 27 h? After the fix cap (2) and the conflict rebases (3) the router started no more runs for it.
2. Why did a conflict count against those caps at all? The caps bound red-CI fix loops (RCA 0029); a conflict is not a loop, it comes back each time main moves, whatever the worker does.
3. Why did the rebases run out? They were spent in the first hours, while main kept moving: each rebase run met a new conflict before the PR merged.
4. Why was the manager the only exit? The cap path files a secretary item and waits; a new changes review was the only thing that reset it.
5. Why did nobody see it as a loop? The cap path treats "used up" as "the PR is bad"; for a conflict it only means main moved again.

## Fix (#4676)
- tools/route-cards-to-workers fix(): a conflict with the fix cap and the rebases used up gets a rebase-only run each time main moves past the main head the last such run saw (table late_rebases), at most MAX_LATE_REBASES (3). It is not counted in the fix cap. The same main head gives no run.
- Only when those are used does the router write one planner backlog entry (PLANNER_BACKLOG, filed by file-standing-card as a worker card). No secretary item for a conflict any more. Red CI and manager asks keep the old cap path.
- Main head unreadable: hold quietly. ROUTE_MAIN_CMD=off keeps the old path.
- tools/route-merge-green-prs logs "a rebase-only run starts when main moves" while runs are left.
- Test: tests/test_merge_conflict_rebase_run.sh.

## Proof signal
No live PR logs the fix-cap conflict line for more than 1 h.
