# Lesson: a fence scenario must run the real guard, and say what it stands in for (#2125)
Topics: testing workers

Phase 8 scenarios drive the real hub, fence-self, epoch-authority, promote and receive-backup. Two parts do not exist yet (the /fence/promote route and the 409 mapping of a fenced write), so the case sets the fence row by SQL and only asks "not 201". The driver's header names each stand-in, so the next card can swap them in. One mutation per scenario edits the real guard line (run-mutation, a temp copy) and the scenario must print FAIL.

Check: `bash tests/test_failover_scenarios_2125.sh` prints 7 `ok` and 7 `caught` lines.

Gotcha: read a live hub's db file for a backup and you miss the WAL (recent writes): make the copy with modules/hub/backup.py.
