# 0023: the secretary stays a module of this repo (for now)
<!-- Index: 0023 Secretary stays a module of this repo || (#6) -->

Date: 2026-12-07. Status: accepted (Claude decided; user asked on #6
whether it should be its own repo "if it gets more complex").

## Context
tools/secretary (queue of GitHub issue activity for the running Claude)
keeps growing: several repos, priorities, a 6-hourly review, reminders
next.

## Options
1. Own repo, required as a dependency (pinned version).
2. Keep it here as one script with its tests.

## Choice
2, for now. Split when a second project needs it, or when it stops
being one file.

## Why
One project uses it. A separate repo adds a version pin, a second CI and
a second place to change for every fix, with no user to benefit yet.
Splitting later is cheap: it is one file plus two test files with no
imports from the rest of the repo.
