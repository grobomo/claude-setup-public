# RCA: the claim gate refused the user's own chat quoted with "> " (#4581)
<!-- Index: RCA: claim gate refused quoted user chat || #4581 -->

## Symptom
post-direct-chat.py posts each direct user chat on the manager's card through secretary say, quoted with "> ". The gate refused 2 of 2 posts (2026-12-30), so the user's words never reached the card.

## Timeline
The gate strips comments, How-to-test and Plan text before it looks for result words (#1646, #4084). Quoted lines were never stripped. Result words in the user's text ("done") tripped TRIGGERS.

## Cause chain (5 whys)
1. Post refused. 2. User text has result words and no Evidence. 3. Quoted text was judged as our claim. 4. No strip rule for "> " lines. 5. No test sent a quoted user line; failures only go to direct-chat.log.

## Why tests missed it
No test posted a quoted line.

## Why nobody noticed sooner (missing alarm?)
Refusals are logged only in direct-chat.log. Not fixed here.

## Fix
claim_gate.check drops lines that start with "> " (QUOTE_LINE) from the body before the trigger check. The Evidence part is not touched. Trade-off: a poster can hide a claim in a quote; the quote must start the line.

## Prevention
tests/test_claim_gate_quoted_lines.sh (a mutant that stops skipping quotes fails it).
