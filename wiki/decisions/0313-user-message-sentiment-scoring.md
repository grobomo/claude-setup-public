# Decision 0313: score user messages with claude -p (haiku)
Topics: workers security
<!-- Index: User message sentiment scoring (#4446) || claude -p haiku, private log -->

Status: accepted (#4446, dl-be03b976, part of #1728).

## Context
The user wants to know when the system caused pain or pleasure, with exact times, for nightly and weekly trends and for the reflections (plans/daily-reflection.md).

## Options
1. Keyword rules: free, but misses tone and sarcasm.
2. Small local classifier: no third party, but a new dependency; needs a rule 6 review first.
3. `claude -p --model claude-haiku-5-5`: the fleet already uses it (tools/check-claims); no new software or service.

## Choice
Option 3, one call per new message, no tools, reply JSON (score, reason, quote). Records go to a mode 600 file in the state dir, never the repo. A local model only after a rule 6 review.

## Why
Cheapest option that reads tone, with nothing new to vet. Community advice (rule 7): Reddit is not reachable by workers; Stack Exchange and github were not searched in this run, so the choice rests on reuse of the existing fleet pattern. Revisit if the cost report shows more than a few percent of the limit.

## Limits
Scores feed reports and ordering only; they never close or hide a pain case (decision 0212). Cost is reported as limit percent (estimate per call), never dollars.
