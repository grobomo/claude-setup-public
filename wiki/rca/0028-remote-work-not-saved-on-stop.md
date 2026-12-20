# 0028: stop-all did not save a remote worker's work
<!-- Index: RCA 0028: stop-all did not save a remote worker's work -->

Found: 2026-12-15, card #630 (seen in the #620 live test, a remote worker stopped).

## Symptom
The journal said "work: remote: not saved" for a remote worker stopped by stop-all. Uncommitted work on the remote host was lost.

## Cause chain
1. Why lost? `stop_all` called the save only for local workers; for a remote one it wrote the fixed text "remote: not saved" (a placeholder from #356) and stopped.
2. Why a placeholder? The save (#326, `tools/save-worker-wip`) runs as the worker through `as-worker` (sudo). A remote host has no such path; the only way in is the forced command `worker-ctl`, which had no verb for it.
3. Why not noticed? The line was in the journal, but nothing treated it as a failure.

## Fix
- New `worker-ctl save USER CARD` verb. `worker-launch save CARD` runs `tools/save-worker-wip-run` from the worker's own checkout, as the worker, 20 s limit.
- `save-worker-wip` was split: its inline script is now the file `tools/save-worker-wip-run`, so the local and the remote save run the same code.
- The router calls the verb before the stop. A failed save (host drop, old worker-ctl, push failure) is journalled as "NOT SAVED (why)" and the stop goes on, like local.
- Tests: `tests/test_route_remote.sh` M1-M5 (order save then stop, journal text, each failure still stops), container checks 7b in `modules/remote-workers/tests/test_worker_ctl.sh`. Mutation: putting the placeholder back fails 5 checks.

## Open
The root-owned copies of worker-ctl and worker-launch on the remote host must be reinstalled (sudo step). Until then the verb is refused and the journal says "NOT SAVED (worker-ctl: bad command)" (test M4).
