# RCA: The user-key card filer was killed with the router pass unit, so 6 ...
<!-- Index: RCA: The user-key card filer was killed with the router pass unit, so 6 ... || #4624 -->

## Symptom
The user-key card filer was killed with the router pass unit, so 6 user keys never got a card

## Timeline
- #4488 (PR 4026): route-start started file-cards as a detached child (Popen start_new_session=True) after pick.
- Since then planner-run/p0-step-file-cards.log is 0 bytes and 6 user keys (dl-db25571b dl-62d53d29 dl-74404fc6 dl-ba5b5e68 dl-02dfb652 dl-31b6ef09) have no card.

## Cause chain (5 whys)
1. Why no cards? The child died before titles_text returned.
2. Why? route-start runs inside the router's transient systemd unit; systemd (KillMode=control-group) kills every process of the unit's cgroup when the pass ends. A new session does not leave a cgroup.
3. Why was that missed? PR 4026 used start_new_session=True, which detaches from the terminal session only; the tests run outside systemd, so the child lived.
4. Why no alarm? No test or alarm read the log, and the fail-open paths (titles None, board error break) printed nothing, so an empty log looked the same as a quiet day.
5. Why was the filer a child at all? It was added to the path that already had the feed and claims paths (RCA user-key-filer-blind option C), not to the clock.

## Why tests missed it
They ran outside systemd. Nothing checked the unit boundary.

## Why nobody noticed sooner (missing alarm?)
The log stayed empty and no alarm compared "cardless user keys" with "log lines". Now every run, and every fail-open path, writes a dated line; worker-alarm RETIRED-KEY uses the filer's own check (p0_step.py named: titles and bodies of the board repos, CLAIMS.carded).

## Fix
- New fast-lane clock job p0-file-cards (every 5 min): its own transient unit (systemd-run --user --no-block --collect, RuntimeMaxSec=300, flock -n), like claude-route-now (decision 0203). It runs `tools/route-start --file-cards`, in the foreground, log appended.
- route-start pick no longer spawns the filer.
- Dated log lines for: titles unreadable, body search failed, board add raised, no board, no feed.
- worker-alarm still_out calls p0_step.py named instead of its own gh titles call.
- Tests: tests/test_clock_job_p0_file_cards.sh, tests/test_route_start_p0_step.sh cases 24-27, tests/test_worker_alarm_retired_named.py.

## Prevention
Rule of thumb: a job that must outlive a pass is its own unit, never a child of one (lesson 4624). Proof signal: a dated line in p0-step-file-cards.log every 5 min, and the 6 keys carded.
