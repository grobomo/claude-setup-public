# 0126: a worker in p0-standby rebases its conflicting PRs under P0
<!-- Index: 0126 A worker in p0-standby rebases its conflicting PRs -->

Status: accepted, 2026-12-18 (card #1498, manager decision for #1420). It narrows how [0110](0110-every-p0-stops-all-workers.md) is applied; it does not change 0110: no worker drops P0 work.

## Context
Under P0 the router holds every fix run on a non-P0 PR (#555: "PR needs a fix; held until P0 ends"). In #1420 four of five workers sat in p0-standby with no P0 card to start, while their approved PRs waited on a merge conflict that only their own worker rebases. The log line appeared 86 times in one day, nothing merged and the MERGE BACKLOG alarm stayed red.

## Options
1. Keep holding all fixes until the P0 ends (status quo).
2. Release every held fix run for a worker in p0-standby.
3. Release only conflict rebases for a worker in p0-standby.

## Choice
Option 3. A rebase is short and needs no new work; red checks may need real work, so they stay held (option 2 rejected). The rule:
- Only a fix of kind "conflict" qualifies, and only when the worker has no startable P0 card this tick (its verdict would be p0-standby).
- A startable P0 card always wins: it is picked first and the rebase waits.
- A fix run already running is not stopped when a new P0 card appears; it ends in minutes.
- Log line: "fix run under P0: worker in p0-standby, conflict rebase only (#1498)".
- The usual fix gates (busy, room, limits, STOP, fix caps) still apply.

## Consequences
- The router remembers a held conflict fix (`p0_rebase`) and retries it in assign() at the point where the worker would become p0-standby.
- Approved PRs can merge under a long P0; the backlog alarm clears.
- Tests: tests/test_route_p0_standby_rebase.sh.
