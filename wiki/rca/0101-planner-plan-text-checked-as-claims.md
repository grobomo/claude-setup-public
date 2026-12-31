# 0101: the claim gate checked a planner item's plan lines as claims
<!-- Index: RCA 0101: planner plan lines checked as claims || the Plan: exemption ends at the blank line after "Plan:", so title, Approach, Unknowns, Files and Acceptance lines reached the extractor (#4356, part of #1728) -->

Found: 2026-12-30, planner draft dl-598b9af0, card #4356. Part of #1728.

## Symptom
A planner post is `[L4 planner] Plan:`, a blank line, then items (`modules/runner/start-planner-run`, `render()` and `item_lines()`). Of the 7 line kinds in an item, 5 are instructions (numbered title, Approach:, Unknowns:, Files:, Acceptance:), yet all 7 went to the check-claims extractor. Card #4356 reports the result: verdicts "unclear", items or whole runs dropped, workers left with no startable P0 card. Numbers from the live metrics could not be read here: this worker's copy of flow-claims.jsonl has 0 planner rows in the last 24 h (other user's state dir). The new test reproduces it: with the drop removed, 5 of its checks fail.

## Cause chain (5 whys)
1. Why were plan lines checked? `PLAN` in tools/claim_gate.py exempts a `Plan:` line only up to the first blank line (#4084).
2. Why did that exempt nothing? The planner puts a blank line right after `Plan:` (it must: readers find a plan by that bare line, #3349).
3. Why was the blank-line end chosen? #4084 aimed at one-paragraph `Plan:` specs in PR bodies and cards; the planner layout was not one of its cases.
4. Why did check-claims not cover it? Its #4197 prepass drops a planner line only when it is made of tagged says spans; plain Approach/Files text is not.
5. Why did no test catch it? The PLAN tests use one-paragraph samples; no test fed a real planner post through `check()` with the planner poster.

## Fix
For the poster `secretary say --as L4 planner`, `check()` cuts each title, Approach:, Unknowns:, Files: and Acceptance: line to its `plan_residue` text before the trigger test and before the hook, so a result ("the bug is fixed") is still checked and Problem:/Found: lines stay whole. Test: tests/test_claim_gate_planner_plan_lines.py, lines from the refused draft.

## Why this fix
Keyed on the poster, not on text shape: another poster that writes "Files:" in a reply keeps today's checks. Reuses plan_residue (#4124) so there is one rule for "a plan line that still states a result".

## Research (rule 7)
- Stack Exchange (datascience, stats, linguistics, ai, softwareengineering), query "check-worthy claim detection imperative sentences instructions false positives": no results. stackoverflow.com is blocked for the search tool, so it was not checked.
- Reddit: not checked; reddit.com is blocked for the search and fetch tools.
- Web search "claim gate plan exemption lines extractor github": no project with this problem. Nearest is Microsoft GraphRAG's claim extractor (https://huggingface.co/spaces/retopara/ragflow/blame/853826a470be9bde44ca2d4707c4f4efc56452b5/graphrag/claim_extractor.py), an LLM prompt for factual claims, not a line-based gate; nothing to reuse.
- From memory, not verified: check-worthiness work (CheckThat! tasks) treats imperatives and questions as non-claims. That matches this fix: plan lines are instructions, so only their factual residue is checked.
