# 0289: check-claims verdict stability, reopened: stable claim line plus majority vote
<!-- Index: 0289: check-claims verdict stability reopened || supersedes 0285; RCA 0083 (#4252) -->
Topics: testing wiki-and-docs

Status: accepted 2026-12-30 (manager, on merge of PR 3818); was proposed 2026-12-30 (worker, card #4252; the manager accepts on merge). Supersedes [0285](0285-check-claims-verdict-stability.md).

## Context
[RCA 0083](../rca/0083-check-claims-verdict-flip.md): a flip was seen. 0285 reopened on a flip: "add the flipping reply as a test and pick B or C".

## Options
- A. Keep as is: refuted by the flip.
- B. Majority of 3 verdict calls: fixes call noise, not a reworded claim; 2-3x cost on the slow path.
- C. Cache keyed by claim plus entry hash: already cached by claim and evidence text; a reworded claim misses it, and a cached yes would only freeze the first answer.
- D. Stable claim text at the LIST step: judge the reply's own line holding the quote (fixed by code), one call per (line, entry).

## Choice
D plus B. D removes the LIST wording from the judge input (cause 2); B outvotes one odd call (cause 3): 2 calls when the first two agree, a third only on a split, and a split with no majority is "unclear" (refused). Verbatim and says-span passes still skip the model. C is not done.

## Consequences
A verdict call is made twice on the slow path (was once). Tests that counted 1 call count 2. Test: tests/test_check_claims_flip_draft.sh.
