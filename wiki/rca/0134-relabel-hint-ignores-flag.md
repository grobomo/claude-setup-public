# RCA: Session facts told the manager to relabel an assign card whose worker flagged it
<!-- Index: RCA: Session facts told the manager to relabel an assign card whose worker flagged it || #4587 -->

## Symptom
Session facts told the manager to relabel an assign card whose worker had flagged it cannot be done

## Timeline
Card #4587 (dl-ee050e40, part of #1728): an assign card kept the manager label after its worker flagged it. The hint printed the relabel command, which would send the card back to the worker with no answer.

## Cause chain (5 whys)
1. The hint said relabel. 2. It read only the cards cache and `done` rows of worker-flags.jsonl. 3. It was written (#4210) for cards the router unlabelled by mistake, not flagged ones. 4. Flag and answer rows were never read. 5. Nothing tied the hint to the flag log.

## Why tests missed it
tests/test_session_facts_assign_manager.sh had fixtures for cards and done rows only.

## Why nobody noticed sooner (missing alarm?)
A hint is advice, not a check; no sensor compares it with the flag log.

## Fix
The hint reads flag and answer rows (card compared as int). Newest row a flag: print the answer-flag/board block line. Blocked label: no line.

## Prevention
Test fixtures for unanswered flag, answered flag, blocked card and a string card in a flag row; a mutation that skips the flag check fails it.
