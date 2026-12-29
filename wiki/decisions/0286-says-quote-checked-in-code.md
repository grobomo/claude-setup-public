# 0286: a PATH:LINE says quote is checked in code
<!-- Index: 0286: says quote checked in code || supersedes 0285 for this form (#4133) -->
Topics: testing wiki-and-docs

Status: accepted 2026-12-29 (manager, on merge of PR 3724); was proposed (worker, card #4133; the manager accepts on merge). Supersedes [0285](0285-check-claims-verdict-stability.md) for the PATH:LINE says form only.

## Context
0285 left the verdict call as is ("No code change. Reopen if a flip is seen"). Planner posts hold many quotes of the form PATH:LINE says: "TEXT". Each took a verdict call, which may refuse a true quote and makes the post slow.

## Options
- Majority of 3 verdict calls (0285): 3x cost on the slow path.
- Code check of the named line, no model call (chosen).

## Choice
In tools/check-claims, `says_ok()` allows a quote that is only that span (optional bullet, evidence tag, period), when PATH:LINE equals the entry, and TEXT (20+ chars) is on that line's row of the window. Neighbour rows, other lines, short text or extra words still go to the model. Counted in "verbatim".

## Why
[RCA 0055](../rca/0055-planner-quotes-without-entries.md): sources pair quote and source in code. A line number is an exact pointer, so code can decide it.

## Not measured
The share of planner posts whose extracted quotes keep the says prefix (compare the verbatim and claims fields of flow-claims.jsonl after deploy).
