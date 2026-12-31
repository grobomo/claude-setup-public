# 0294: The VPS B live run is a worker card; the user runs each root step as a gsu steps file
<!-- Index: 0294 VPS B live run: claude6 owns it, the user runs each root step as a gsu steps file || accepted, assign-of-1199 (#4315) -->
Topics: workers security

## Context
The assisted console run (wiki/howto/assisted-console-run.md) said "Needs the user and manager" on 14 steps. That made the manager a step in the run: it had no root, no credential and nothing to type, so every step waited on a person who could do nothing with it.

## Options
1. Keep the manager in the loop: slow, and the manager holds no right the step needs.
2. A worker runs the root steps: never allowed (no sudo, no credential).
3. A worker (claude6) owns the run and plans it; the user, who alone has the right (gsu), runs each root step as a steps file; the manager only reviews the PRs.

## Choice
Option 3. The root steps are grouped into six steps files (wiki/queue/dl-e1d9a3f2-1 to -6) in the order of the customer waits. Each runs one allowlisted wrapper, `gsu-console-step.sh MODE`; steps files hold plain words only, so the target address, customer lines and login are typed at the root terminal and never sit in the repo. The credential stays typed hidden at the terminal.

## Why
A runbook should name who runs each step, and only the person with the right gets it. The wrapper keeps every secret out of git and out of argv, and prints only pass/fail lines for the worker to read.
