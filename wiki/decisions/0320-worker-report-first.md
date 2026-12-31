# 0320: The worker's report first, inference only as fallback
<!-- Index: 0320 Worker report first || the router reads structured_output; the old inference is fallback until the builds cutover (#4519) -- accepted -->
Topics: workers routing

Status: accepted 2026-12-31 (card #4519, part of #1728)

## Context

Workers ran `claude -p --output-format json` with no schema. The router guessed the result from the last message, the exit code and the PR state. HANDOFF_SCHEMA existed only in modules/runner/run-task.

## Options

1. Keep guessing. No change, but every new ending phrase needs new router code.
2. Run ends with a report (status done, continue or blocked), read first; guess only when it is missing.

## Choice

Option 2. The schema lives once in modules/runner/handoff_schema.py; run-task and tools/route-start (--json-schema) use it; the router reads structured_output.status. done: the existing PR check runs, and if it fails the note on the card tells the next run. blocked: one flag with the summary and questions. continue: restart as now. No valid report: one "report missing: CARD WORKER rc N" line, and the count in the tick summary.

## Why

The worker states its own result in a typed form, so the router stops parsing prose. Counting the missing reports shows when the fallback can go.

## Removal

The old inference is a fallback only. It is removed at the builds cutover (#1728), when the count stays at 0.
