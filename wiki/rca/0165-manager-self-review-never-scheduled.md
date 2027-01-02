# RCA: the manager's daily self-review was never scheduled (#4684)
<!-- Index: RCA: manager self-review never scheduled || step 1 fixed in #4684, part of #1728 -->

Found: 2026-12-31, planner draft dl-41487130. Part of #1728. User, direct chat 2026-12-31 14:48 CST: "id like you to be monitoring your own output and looking for ways to automate and delegate. the goal is to increase your idle time".

## Symptom
Figures from the card (planner's evidence, not re-measured here: a worker cannot read the manager's transcripts): the manager made 6449 tool calls in 24 h, 623 of them pr-review (137 min), and nothing reported it. A by-hand run of tools/count-hand-chores over all project dirs said 7182.

## 5 whys
1. Why did nothing report it? tools/count-hand-chores (#4580) runs only by hand: no timer, no session-facts line.
2. Why no timer? #4580 was cut from steps 1-2 of dl-73948110; steps 3 (one automation card per chore) and 4 (daily run, session-facts line, correction case on a rise) never got a card.
3. Why did nobody notice the dropped steps? Nothing checks that a card covers every Plan step of its delegate (sibling delegate dl-62421267).
4. Why would even a by-hand run mislead? The counter's default read every dir under ~/.claude/projects (receptionist, auditor too): 7182 vs 6449.
5. Why did the default read all dirs? It was written for one baseline count on one host, where "all projects" looked like "the manager".

## Fix
- Step 1 (#4684): the counter reads only the project dir of its working directory by default; `--project P` or `--all-projects` for others. Test: tests/test_count_hand_chores.sh (a second project dir is not counted).
- Steps 2-3 (#4688): clock user job write-hand-chores-fact (daily) and a session-facts line, STALE after 36 h. Test: tests/test_hand_chores_fact.sh.
- Steps 4-6 (daily post, delegate rows with a no-duplicate test, correction case): next PRs of #4688, each "(part of #4684)".
