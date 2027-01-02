# 0265: P0 borrow wait default 8 min, not 15 (#3851)
<!-- Index: 0265 P0 borrow wait 8 min || accepted, supersedes the 15-min value of 0254 -->
Topics: board-and-github

Amends: 0188

Superseded by 0314 (#4453): P0 borrowing is off; this record is history.

Status: accepted 2026-12-28. Supersedes only the default wait (15 min) in 0254; the rest of 0254 stands.

## Context
0254 lets a worker idle in p0-standby borrow a normal card after P0_BORROW_AFTER_MIN minutes, default 15. A replay of router-history.jsonl over 3.6 h found 44 standby spells; 18 ended between minute 5 and 15, so the 15-min wait kept workers idle. The manager set P0_BORROW_AFTER_MIN=8 in the host env as an override (#3851).

## Options
1. Keep 15: P0 starts never wait on a borrowed run, but about 120 idle worker-min per 3.6 h are lost.
2. 8 min: gives most of that back; in the replay 4 P0 starts would wait 6-10 min each.
3. 5 min or less: more borrows, more P0 delay, little extra gain.

## Choice
Option 2: default 8 in tools/route-cards-to-workers. The env var still overrides it, so the host override can be removed.

## Why
The replay shows the idle cost of 15 is large and the P0 delay of 8 is small and bounded. Undo: revert the PR.
