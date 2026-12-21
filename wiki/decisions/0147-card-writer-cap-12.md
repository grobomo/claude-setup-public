# 0147: P0 card writer cap raised to 12 cards per hour
<!-- Index: 0147 P0 card writer cap 6 -> 12 (#1420) -->
Topics: workers

Status: accepted, 2026-12-20 (P0 #1420). Changes only the cap value from 0138; the rest of 0138 stands.

## Context
On 2026-12-20 at 05:00 CST, flow-line showed busy 31% with 3 free workers. Router ticks said `p0-standby`: every open p0-of-1420 card was already running or in review. The card writer had made 6 cards in the past hour, which is the 0138 default cap, so it stopped. Workers waited until the rolling hour opened again.

## Options
1. Keep 6 and accept idle workers under P0.
2. Raise `ROUTE_CARD_CAP` in the router env.
3. Release workers to non-P0 cards (refused by the P0 rule: idle workers get P0 sub-cards, not a release).

## Choice
Option 2: `ROUTE_CARD_CAP=12` in the router env file (claude-wake.env).

## Why
5 workers with 15-40 minute runs use about 8-15 cards an hour, so 6 starves them. The cap exists to stop a board flood. 12 still limits that, and the overlap and duplicate checks from 0138 still apply. To undo it, delete the line.
