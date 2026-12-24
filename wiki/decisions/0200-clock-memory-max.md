<!-- Index: 0200 Clock jobs: memory_max in the manifest || cap a job in a transient scope (#2604) -->
# 0200: Clock jobs get an optional memory_max (#2604)

Topics: deploy-and-services
Status: accepted

## Context
Folding a timer into a clock job (#1728) dropped the old unit's `MemoryMax=` line: brief-manager-pr 2G (#2587), snap-live-app 600M (#2593), queue-ask 300M (#2528), sweep-needs-you 300M (#2525). A runaway job could then use all RAM.

## Options
1. Document that the tool's own timeout bounds the job. Time is not memory.
2. Cap the whole clock service. One job's cap would apply to all.
3. Manifest key `memory_max`; the runner wraps that job in `systemd-run --scope -q -p MemoryMax=X` (plus `--user` in the user clock).

## Choice
Option 3. The value is digits with an optional K, M, G or T; anything else is a bad manifest (one pain, job skipped). No key: the job runs exactly as before.

## Why
It restores the old per-job caps with the same mechanism systemd used, and keeps the cap next to the job's timeout in its manifest. A scope that cannot start (no user bus) fails the job and raises a pain line, so a missing cap is never silent. The cap is on the job's process tree; the timeout kill still works because systemd-run execs the job inside the scope.
