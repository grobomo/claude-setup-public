# RCA 0173: the manager ran a recurring chore item by hand
<!-- Index: RCA 0173: the manager ran item 10416 by hand, a recurring chore with no gate || #4734 -->

Topics: workers
Correction: 2026-12-31 20:06 CST
Prevents: dl-8c384ae2
Found: 2026-12-31, by the user, card #4734. Fix: plan [scheduled-chore-agents](../plans/scheduled-chore-agents.md) (cards not built yet).

## Symptom
The manager ran secretary item 10416 by hand. The item was a recurring chore; it arrived with a list of steps, and the manager did them one by one, as it does for the other chores (deep GitHub review, wiki review, QA notes, refused DONE ALREADY rechecks, worker-flag reads, waiting manager steps, proposed decisions). The user's words: recurring chores should run as their own agents and the manager only checks that they run.

## Timeline
- 2026-12-28..30: `tools/count-hand-chores` baseline: 11063 manager tool calls in 3 days, all kinds, 2935 of them other-bash (#4580).
- 2026-12-31 (before 20:06 CST): item 10416 done by hand.
- 2026-12-31 20:06 CST: the user names the class; card #4734 opens the plan.

## Cause chain (5 whys)
1. Why did the manager do item 10416 by hand? The item text was a step list addressed to whoever reads `secretary next`, and the manager is the only reader.
2. Why is the manager the only reader? A chore of any kind becomes a secretary item (kind `review`, `alert`, `role`, ...) or a manager-labelled card; only the manager session consumes them. No kind has another owner.
3. Why no other owner? Chores were added one at a time as timers that queue an item (for example `review-due` in tools/secretary), never as a job that also does the work. Tools that do the mechanical part exist (write-qa-notes, retest-refused-done) but a person still has to start them.
4. Why did no gate stop it? The hand-work guard (decision 0327) and nudge only match patterns of PR send-backs and a few chores; nothing knows which items are chores, so hand work on one is allowed.
5. Why was it not seen as a class? `count-hand-chores` counts calls by chore but no meter says which chore kinds have an agent, so a kind without one looked like normal manager work.

## Why tests missed it
The tests check each tool, not who ends up doing the work. `check-item-text-no-hand-work` (#4683) matches only phrases such as "by hand" in the strings of python tools; a step list like REVIEW_TEXT in tools/secretary is not matched.

## Why nobody noticed sooner (missing alarm?)
"Hand work 24h" shows the total; it does not show which kinds have no agent and it has no target per kind.

## Fix
Plan [scheduled-chore-agents](../plans/scheduled-chore-agents.md): inventory of every kind, one `claude -p` job per kind, a one-line result to the secretary, a health line per agent, and a gate. This page and the plan are the first step; the jobs are cards.

## Prevention
- Inventory test: a secretary kind or chore playbook with no row in the plan's table fails (card 1 of the plan).
- Health line per agent in SESSION FACTS and the weekly "Hand work 24h" fall (plan sections 4, 5).
- Gate: the manager's hand work on a chore kind that has an agent is refused (plan card 6). Until built, this is a board card, not done.
