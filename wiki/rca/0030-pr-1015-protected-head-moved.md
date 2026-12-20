# 0030: worker PR 1015 open 8 h (limit 4 h): approval went stale, nobody alerted
<!-- Index: RCA 0030: worker PR 1015 open 8 h, stale approval not alerted (#1367) -->

Found: 2026-12-18, card #1367 (reflection scorecard, #325). Fix: this card.

## Symptom
Scorecard: oldest open worker PR #1015 waits 8.0 h; limit 4. The scorecard is right (createdAt, see lesson #1067).

## What the PR comments show
1. 03:19 the manager approved head 34c896e.
2. 03:40 the manager pushed a new commit: a workflow file (workers cannot push workflows). That head is a protected path, so the sweep said "not merged: protected path" and put it in the review inbox.
3. 05:15 the last sweep comment; CI was still pending. Later merges of main moved the head again (last at 11:09).
4. No alert, no card for 8 h.

## Cause
`alert_protected()` in `tools/route-merge-green-prs` (#805) alerts "approved but protected: hand-merge it" only when a valid `.ok` exists for the CURRENT head. The manager's own push made the head new, so the old `.ok` no longer matched, no alert fired, and the sweep's comment ("the manager or the worker acts on it") names two parties who both believed the other had it. OLD PR (#1067) fires in the watchdog only after 4 h and cannot say what to do.

## Fix
`alert_protected()` also fires, once per head, when an `.ok` exists for an OLDER head of the same PR. The alert says the head moved after the OK, so the manager re-checks the new commits and hand-merges. Tests in `tests/test_route_merge_green_prs.sh` (#1367); mutation (old-head branch off) turns the new test red.

## Not done
The 05:15 to 11:09 "CI pending" gap (queued runners) is not visible from a worker clone.
