<!-- Index: 0243 Planner draft supply: chain the next draft on a post (#3507) -->
# 0243: Planner draft supply: chain the next draft on a post (#3507)

Topics: workers board-and-github
Status: accepted

## Context
One tick posts at most one draft per 15 min. A draft needs 8 items at most, so a board starved of cards stays starved for 15 min after a post, while workers idle (part of #1728).

## Options
1. Two drafts at once: two draft processes in parallel each tick.
2. Chain: after a post, if the run has time left, start the next draft in the same run, without waiting for the next clock tick.

## Choice
Option 2. The second pass skips the 15-min window, gets the time left under the 2100 s unit limit (at least 300 s, else none), and drops any item whose step key is in the newest posted row of planner-ticks.jsonl, so a post never repeats one. PLANNER_CHAIN=0 turns it off.

## Why
Two parallel drafts cannot see each other's items, so they would repeat steps and double the Opus cost every tick, starved or not. A chain runs only after a real post, and the second draft sees the first one's step keys. Cost: a tick that posts may run up to about 35 min.

## Undo
Revert the PR, or set PLANNER_CHAIN=0.
