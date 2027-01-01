# RCA: a split run that filed cards could not close a step key main already has (#4765)
<!-- Index: RCA: split done-key needed an empty cards list || fixed in #4765, part of #1728 -->

Found: 2026-12-31, planner draft dl-5138692b. Part of #1728, #4198 (one cause of dl-783f3a5b).

## Symptom
The 02:16 CST split of #1728 filed 1 planner-draft card and said "dl-4a22fefc: skipped, tools/repin-queue-steps is already on main", with no "Step key done" line. The key (6 claims) was offered again.

## 5 whys
1. Why offered again? The key was never closed with delegate --done.
2. Why not closed? split_key_done ran only when the cards list was empty (the `if not items` branch).
3. Why did the run not give the line? The multi-head prompt asked for the line "and an empty cards list"; a run that files draft cards cannot give that, so it wrote prose.
4. Why did the two rules clash? Single-key runs file only their own card, so empty meant done. Multi-head runs (#3578) file draft cards first; the rule was copied unchanged.
5. Why did nothing catch it? The test only covered the empty-list case.

## Fix
- Router: split_key_done runs for every parsed split result, with the same own-claim check; an empty split returns early only when it closed a key.
- route-start: both prompts ask for the line after the json block, one per done key, empty list or not.
- Test D9/D10 (1 card + done line closes the key; other key closes nothing). Mutant restoring the empty-list condition fails D9.

## Left
Closing dl-4a22fefc once is a live planner-state action (delegate --done): listed under Needs the manager in the PR.
