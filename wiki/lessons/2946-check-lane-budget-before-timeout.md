# Lesson: check the clock lane budget before picking a new job's timeout (#2946)
Topics: deploy-and-services testing

The card asked for a 120 s timeout on a new fast-lane clock job. `tests/clock/test_user_jobs_budget.py` adds every job's timeout (sum / 4 + the largest) and refuses a lane over its limit: the fast lane was at 352.5 of 360 s, so 120 s failed it and only 30 s fits. Run that test right after adding a manifest, and pick the timeout from the room left, not from the card.

Also: a stub for a tool that the caller runs as `sys.executable PATH` must be Python, not a shell script; a `#!/bin/sh` shebang is ignored there.
