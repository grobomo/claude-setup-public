# 0215: The P0 split files the planner's draft cards when no newer manager Plan exists (#3021)
<!-- Index: 0215 The split files the planner's drafts when they are newer than the manager Plan -->
Topics: workers

Status: accepted (manager decides, decision 0069; card #3021, part of #1728). Supersedes the last line of 0184 ("the manager still files the cards"); 0184 is not edited.

## Context
The planner drafts cards when workers starve (0184), but the split reads only the manager's Plan, so the drafts wait for the manager and workers sit idle.

## Options
- (a) The manager still files the planner's cards, as now.
- (b) The split files drafts newer than the newest manager Plan.
- (c) The split files drafts only after a wait.

## Choice
(b). split_prompt adds the newest "[L4 planner] Plan:" comment as "Planner draft cards (not reviewed by the manager)" when it is newer than the newest manager Plan. SPLIT_RULES files the manager's Card items first, then each draft as one card, with "Why: planner draft STEP" and "Undo: revert the PR".

## Why
- The pipeline runs with the manager off; (a) starves workers, (c) adds a delay with no extra review.
- Safe: the planner already limits itself (3 items, no dupes of main or open cards), the twin and file-overlap rules still apply, and every card is one revertable PR.
- A newer manager Plan wins: the drafts are then stale and left out.

Community check: none, an internal sequencing choice (rule 7: no outside option to compare).
