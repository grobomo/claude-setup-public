# 0285: check-claims verdict stability: no fix needed (0 flips in 15 runs)
<!-- Index: 0285: check-claims verdict stability || RCA 0046, #4115, #4084 -->
Topics: testing wiki-and-docs

Status: accepted 2026-12-29 (manager, on merge of PR 3698); was proposed 2026-12-29 (worker, card #4115; the manager accepts on merge). Supersedes nothing.

## Context
[RCA 0046](../rca/0046-claim-gate-wrong-entry.md): #4084 maps each `(evidence N)` tag to a fixed claim and entry in code, so a flip could only come from the verdict call. #4115 asked to measure it: 5 runs on each of 3 saved replies (verbatim quote, paraphrase, labelled opinion), yes-cache off.

## Options
- A. Do nothing; record the measurement. 
- B. Majority of 3 verdict calls: 3x cost on the slow path.
- C. Yes-cache keyed by claim plus entry file hash: a yes is already cached by claim and evidence text, so this adds little.

## Choice
A. The run gave yes x5, yes x5, no x5: 0 flips in 15 calls (table in the RCA). B and C would add cost or code for a problem not seen. The measure script came from the worker's flag on the card; the manager ran it with a logged-in model and the worker did not see the raw output, only the manager's copy of the three result lines.

## Consequences
No code change. Reopen if a flip is seen: add the flipping reply as a test and pick B or C then.
