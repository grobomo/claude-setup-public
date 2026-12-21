# 0158: P0 card writer cap raised to 20 cards per hour
<!-- Index: 0158 P0 card writer cap 12 -> 20 (#1728) -->
Topics: workers

Status: accepted, 2026-12-21 (manager, P0 #1728). Changes only the cap value from 0147; the rest of 0138 stands.

## Context
On 2026-12-21 at 06:19 CST the router said "card cap reached (12 per 3600s)" while claude2, claude4 and claude5 waited in p0-standby. The split runs of the past hour (router `routes.db`, table `splits`) started at 11:37, 11:44, 11:50 and 11:59 UTC and made 1, 4, 2 and 5 cards: 12, the 0147 cap. The first slot would open at 12:37 UTC, about 17 minutes of idle for 3 workers.

0147 estimated 8-15 cards an hour for 5 workers with 15-40 minute runs, and put the cap at 12, inside that range. So the cap binds whenever runs are short.

## Options
1. Keep 12 and accept idle gaps.
2. Raise the cap above the demand range, so it only stops a flood.
3. Turn the cap off (`ROUTE_CARD_CAP=0`).

## Choice
Option 2: `ROUTE_CARD_CAP=20` in the router env file (claude-wake.env).

## Why
- 5 workers with 15-minute runs use 20 cards an hour (5 x 60 / 15), so 20 covers the whole range.
- The cap exists to stop a flood (the #1420 P0 grew to 203 sub-cards, wiki/plans/rebuild-master-plan.md). 20 an hour still stops that, and 0138's target (startable cards below free workers + 2) keeps the writer from running ahead of the workers.
- Option 3 drops the flood guard.
- To undo it, set the line back to 12.
