# 0072: router has no usage cap (use 100% of quota)
<!-- Index: 0072: router has no usage cap (use 100% of quota, #612) || accepted -->

Status: accepted, 2026-12-15 (card #612). Decided by the user.

## Context
Since #239 step 2 (2026-12-12) the router stopped handing out
cards when the 5-hour limit was at 80% or the weekly limit at
90% (`ROUTE_MAX_5H`, `ROUTE_MAX_7D`). On 2026-12-15 the weekly
limit sat at 91% for hours: all three workers idle from about
06:34 to 11:07 CST with cards queued. The user: "no point not
using the quota while we have it" and "dont put a cap on the
router. use 100%". RCA:
[0021](../rca/0021-workers-idle-usage-cap.md).

## Options
1. Keep 80/90 (a reserve for the manager).
2. Raise to 98/98 (small reserve).
3. No cap: default 101, so the gate never trips; the variables
   stay for anyone who wants a reserve.

## Choice
Option 3. Unused quota is lost at the reset; a worker that
hits the real limit just stops until it resets, which is the
same result as the cap, only later.

## Consequences
- The manager can run out together with the workers. Accepted:
  the user said 100%.
- Tests set `ROUTE_MAX_5H=80` to keep testing the gate itself.
