# 0188: During the P0, idle workers take only P0 cards (#2514)
<!-- Index: 0188 Idle workers take only P0 cards during the P0 || accepted, user answered No on #1728; amended by 0254, 0265 (borrow, #4703) -->
Topics: workers

Status: accepted, 2026-12-23. Part of #1728.

## Context
During the P0 the router sometimes has no P0 card for an idle worker. The user was asked on #1728: may idle workers take P1 cards when the router has no P0 card for them? The answer (2026-12-23) was No.

## Options
1. Yes: P1 cards fill idle time. Workers stay busy, but P1 work competes with the P0 for review, merges and test locks.
2. No: P0 cards only. Chosen.

## Choice
While the P0 is open, the router gives an idle worker only P0 cards. With none left, the worker waits in p0-standby.

## Why
It is the user's answer. It keeps the P0 the one thing under review and avoids P1 PRs that conflict with it.

## Cost
Workers wait in p0-standby when the Plan runs dry, so they can sit idle. The manager answers by writing the next Plan, which gives them P0 cards again. This replaces "keep every worker busy" only for the P0 period.

## Not changed
No code changes: this records the rule only.
