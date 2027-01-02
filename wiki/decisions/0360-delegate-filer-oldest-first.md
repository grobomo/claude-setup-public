# Decision 0360: the delegate filer cards oldest first (#5263)
<!-- Index: Decision 0360: filer order is oldest first within a band || #5263 -->
Topics: workers

## Context
Newest first (#4864) starved the oldest key under a steady inflow (RCA 0259).

## Options
A: oldest first in a band. B: newest first, but a key over 60 min jumps the queue.

## Choice
A.

## Why
One sort key, no threshold to tune, and a key's wait is bounded by backlog over the cap. B keeps fresh-first but needs the 60 min constant kept in step with tools/delegate. Cost: after a long outage, stale keys go first; the 24 h limit drops the very old ones.
