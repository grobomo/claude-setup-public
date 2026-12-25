# 0211: Pain sensors get positive signals that never touch the pain path (#2953)
<!-- Index: 0211 Pain positive signals || accepted, part of #1728 -->
Topics: monitoring

Status: accepted 2026-12-25 (card CO of the #1728 plan). Plan: wiki/plans/pain-positive-signals.md.

## Context
Pain sensors are silent when healthy, so healthy, broken and not-run look the same, and the only score is "no pain", which rewards silencing a sensor (specification gaming).

## Options
1. Keep silence; rely on the heartbeat sensor alone.
2. Add positive signals (signed margin, code-verified good events, streaks) on a separate path that only reports and priorities read.
3. Let positive signals offset pain (a net health score).

## Choice
Option 2. Rewards never lower, hide or delay pain. Good events come only from code checks, never self-reports. Only sensors tagged noise may adapt their limit, within fixed bounds; safety sensors never adapt.

## Why
- Option 1 proves a sensor ran, not how close it is to pain.
- Option 3 lets a stream of easy wins mask a real fault: the exact gaming we want to stop.
- Margins match SRE practice (error budgets, burn rate); fixed thresholds for safety follow the SRE advice against learned "magic" thresholds.
