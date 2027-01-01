# RCA: free-specced-manager-cards handed a card back to workers every hour (#4775)
<!-- Index: RCA: free-specced job re-frees a given-back card || fixed in #4775, part of #1728 -->

Found: 2026-12-31, planner draft dl-db104561. Part of #1728.

## Symptom
#4219 went manager -> worker-ok at 05:58Z, 06:59Z and 07:59Z. Each time the router put manager back after a worker said DONE ALREADY or can't do (06:51Z, 07:19Z, 08:04Z): 3 wasted worker runs. A --dry-run still printed "would relabel #4219".

## 5 whys
1. Why was it relabelled hourly? The job skips a card only if a comment matches BACK, and nothing matched.
2. Why? BACK knew 4 texts (ended without a PR, not started, no answer, flagged Nx); the DONE ALREADY and FLAG paths wrote none of them (a flag wrote no card comment at all).
3. Why two lists? The job guessed the router's wording by regex; the router had no shared marker.
4. Why not caught? The test only used the "ended without a PR" text.
5. Why did it persist? A Plan: line in the body makes the card look specced forever.

## Options
Reddit: not asked (internal). A: add more regexes (breaks at the next new wording). B: one marker written by the router in every hand-back path, one module both sides read (chosen).

## Fix
tools/giveback.py holds MARKER and the legacy regex. The router tags the flag, DONE ALREADY (refused), failure, repeat-flag and merged-PR notes. The job skips a card whose newest give-back comment is after its newest Plan: comment (a body Plan: counts as oldest). Tests: tests/test_clock_job_free_specced_manager_cards.sh; a mutant that drops the check fails.
