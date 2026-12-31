# RCA: merge sweep merged a PR while the manager's send-back sat in the outbox (#4339)
<!-- Index: RCA: merge past a queued send-back || #4339, part of #1728 -->
Topics: workers testing

## Symptom
PR 3833 was merged by the sweep 69 s after the manager's send-back was queued in the secretary outbox, and 39 s before the relay posted it. The send-back never stopped anything.

## Cause chain (5 whys)
1. The sweep merged. Why: route-prs said no "changes" for PR 3833.
2. Why: route-prs reads only comments posted on GitHub.
3. Why nothing was posted: every manager post goes through the secretary outbox and the relay sends it later (up to minutes).
4. Why the gap was open: the merge gate and the queue were built apart. The queue's own state was never a gate input (lesson 948, a gate in two places).
5. Why no test caught it: tests faked route-prs and the comments, never an unsent outbox row.

## Fix
- tools/route-merge-green-prs queued_sendback: after route-prs finds no send-back, read secretary.db (read-only) for the newest unsent live outbox row of the PR. If its last line is the changes marker and it is newer than the head commit (or the date is unknown), do not merge. A push after the row clears it; once posted, route-prs takes over.
- Chosen over a local hold file written by `secretary say`: one reader, no second state to clear.
- Tests: tests/test_route_merge_green_prs_queued_sendback.sh. Mutations: dropping the check, or the date compare, fail it.
