# RCA: parts named in a spec were never filed as cards (#4361)
<!-- Index: RCA: later spec parts never filed || #4361, part of #1728 -->
Topics: workers wiki-and-docs

## Symptom
Two plans split work into parts, part 1 merged, and no card was filed for the rest. #3950 says "Parts 2-4 follow" and only #4281 exists. #4162 says "Parts 2-4 are later cards" and its plan status lists "Next cards" with no card. The user had to chase each one. A search of wiki/plans on 2026-12-30 (grep for "later card", "Next cards", "Part N follow") hits 11 of 208 plan files; I did not audit each hit, so some are prose, not open work. 112 of 208 plan files have no "## Phases" list, so the planner cannot see any part in them.

## Cause chain (5 whys)
1. The later parts had no card because nobody filed them.
2. Why: the spec names them in prose ("Parts 2-4 follow"), and filing is a manual step that the author, a worker on a part 1 card, treats as the manager's job.
3. Why the planner did not file them: it cards phases only from a numbered "## Phases" list (decision 0097). Prose and "Next cards" lines are invisible to it.
4. Why 0097 did not cover it: it fixed idle workers (plans with no list at all). It did not require every named part to be in the list, and the lint checks that a list exists, not that it is complete.
5. Why nothing caught it: no check compares the parts a spec names with the cards that exist. The merge of part 1 triggers nothing.

## Why the system let it happen
The only link from a spec to its cards is a human remembering. Silent loss shows no failure signal, so it surfaces only when the user asks.

## Fix
Decision 0300 weighs three options and names the build card.
