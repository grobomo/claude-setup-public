# 0198 A 1-minute lane for clock user jobs (#2596)
<!-- Index: 0198 clock user fast lane || accepted -->
Topics: deploy-and-services

Status: accepted 2026-12-23. Part of #1728 (card G).

## Context
Decision 0190 runs all user clock jobs from one cleanups job, `clock-user-jobs`, every 900 s. Two jobs folded in from faster timers slowed down: deadline-tick (old timer every 3 min) and secretary (every 2 min) now ran every 15 min. A push alert or a relayed reply up to 15 min late defeats their purpose.

## Options
- A second cleanups job, `clock-user-fast`, every 60 s, on its own dir user-jobs-fast.d and its own state dir, listed first (chosen).
- Run clock-user-jobs every 60 s and scale every `every` by 15 (rejected: touches every manifest, and a slow daily job would share the 1-min tick and its timeout).
- Bring back the two systemd timers (rejected: #1728 folds timers into the clock; it would undo #2580 and #2582).

## Choice
Option 1. run-cleanups.sh runs jobs in list order, so the fast lane goes first and a slow cleanup in the same run never delays it. Timeout 5m: the worst tick is (120+100)/4+120 = 175 s. The fast lane holds only `every` manifests; the budget test refuses `at` there.

## Why
Smallest change that gives back the old cadence (deadline-tick every 3 min, secretary every 2 min): one new line, two moved jobs, no change to jobs.py.
