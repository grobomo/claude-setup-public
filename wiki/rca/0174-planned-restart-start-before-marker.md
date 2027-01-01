# RCA: a planned restart left ~82 s with no Claude (#4735)
<!-- Index: RCA: planned restart start ran before the marker || fixed in #4735, part of #1728 -->
Topics: deploy-and-services

Found: 2026-12-31, planner draft dl-b5e53363. Part of #1728.

## Symptom
10 of 10 planned restarts left about 40 s with no Claude and about 82 s until the new session started (card #4735). The log line "planned restart: waiting" from start-claude-work.sh (#3876) never appeared.

## Cause chain (5 whys)
1. Why no new session for ~82 s? The +20 s start exited "ok: a Claude holds the lock; nothing to do"; the next try was claude-work.timer, 60 s later.
2. Why did it exit? It found no fresh RESTART-HANDOFF, so it skipped the lock wait and saw the old session's live lock.
3. Why no marker? restart-claude-work.sh scheduled the start, then ran `timeout 40 tools/doing` (board sync, often slow), and only then wrote the marker and sent SIGTERM. The start fired while `doing` still ran.
4. Why that order? #1631 added the `doing` call in front of the marker step without looking at the timing against the start delay added earlier.
5. Why did no test catch it? The test's fake `doing` returned at once, so the order never mattered in the test, and no check looked at whether the marker existed when the start ran. The lock wait loop was tested only from the start side with a marker already in place.

## Fix (#4735)
Options: (a) reorder: marker and HANDOFF-EXPECTED first, then schedule the start (now +1 s, it waits on the lock), then `doing` in the background, then SIGTERM; (b) keep the order and only background `doing`; (c) chain the start on the old session's exit (ExecStopPost or a watcher). Chose (a): it removes the dependency on `doing`'s speed at all, reuses the existing lock wait (which also guards against two Claudes: the start never runs while the lock is held), and adds no new unit. (c) needs unit changes and the cl wrapper, not the service, owns the lock.

Test: the fake `doing` now sleeps 3 s, and check 5f fails unless the start saw the marker. A mutation back to the old order fails 5f.
Reddit: asked via broker.
