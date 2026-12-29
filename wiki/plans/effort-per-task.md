# Plan: wire pick_effort into worker launch (#4012)
<!-- Index: Plan: effort per task wiring || next card after dl-b1952d7b -->

Not done here: route-start and modules/remote-workers/* are edited by dl-b1952d7b. Do this after it merges.

1. route-start: where effort() is read, call pick_effort.pick(labels, size, plan_text, fix_runs) when ROUTE_EFFORT is unset. An explicit ROUTE_EFFORT (or off) still wins.
2. Inputs: card labels, PR diff lines (None before a PR), plan text, count of fix runs.
3. worker-launch: pass the level as --effort (sudo drops env, lesson 814).
4. Log "LEVEL - REASON" in NAME.effort next to the run files.
5. Test: fake card inputs, check the flag and the NAME.effort line. Mutation per rule.
6. Watch fix-run rate before and after (as 0101).
