# Plan: split a big task into sub-tasks that run on several runners (#2083)
<!-- Index: Split big tasks across runners (#2083) || step 1 sub-plan: when to split, who splits, the cap, hub parent, dispatcher, tree -->
Topics: workers

Status: planned, 2026-12-30. Step 1 of the card; steps 2-4 are separate PRs (section 6). Part of the follow-up to #1728. Builds in the new system (hub, dispatcher), not the router, which Phase 6 retires (wiki/plans/rebuild-master-plan.md, section 10).

## 1. Today
- Only a P0 is split. The router's split run writes `p0-of-N` cards from the P0's newest "Plan:" comment (decision 0138), at most 20 cards an hour (decision 0158). Both go away with the router.
- The hub has no parent link between tasks: `Task` in modules/hub/contract/hub-api.json has `id, title, state (ready|claimed|done), payload, hold`. (`parent` there belongs to a case, not a task.)
- The dispatcher (modules/runner/dispatch.py) lists ready tasks, asks the limiter for a slot, claims, starts `run-task`. It never creates tasks.

## 2. When a task is big enough to split
All must hold (a pure function `splittable(task)` on the task payload, so a test can run it with no model):
1. Its plan names 3 or more steps, and each step names its own files (a step with no file is not independent).
2. No file appears in two steps (two runners on one file conflict; such a plan is not split, it runs as one task).
3. It is not itself a sub-task (depth 1 only: a sub-task never splits again; this stops the #1420 flood where a P0 grew to 203 cards).
4. It has no hold and has not been split before (the split is journaled, so a retry never splits twice).
Any priority qualifies (the user's ask). A plan with 2 steps or fewer runs whole: the split costs one run and gains nothing.

## 3. Who splits
A split is a task of its own, role `planner`, created by the dispatcher (section 5) and run by any runner like any other task. It reads the parent's plan and creates one sub-task per step with `POST /tasks` (payload: `parent`, the step text, its files, and the parent's priority), then completes with outcome `split`. A model run is not needed for a plan that already has numbered steps and files: the split task then only parses the plan (cheap, testable); the model is the fallback when the plan is free text.

## 4. The cap
- At most 6 sub-tasks per parent (more steps: the last steps are joined into one sub-task).
- At most 20 new tasks an hour from splits, counted from the hub journal (decision 0158's value, now in the hub, so nothing is lost with the router).
- A split starts only when idle runners exist and no ready task fits (section 5), so the writer never runs ahead of the runners (the 0138 rule: startable tasks below free runners + 2).
- Duplicate sub-task titles for one parent are dropped.

## 5. Hub and dispatcher
Hub (step 2, contract and stub first, as the Phase 1 rule says):
- `TaskNew` and `Task` get an optional `parent` (task id). Migration 007 adds a nullable `parent` column and an index.
- A parent whose split is done leaves `ready` for a new state `waiting`; the dispatcher never claims it. When the last sub-task is `done` the hub moves the parent to `done` (event `task.completed`) in the same write. A sub-task that is given up (attempt limit) keeps the parent `waiting` and raises pain; the parent never closes with an open child.
- `GET /tasks?parent=ID` lists children (feeds the tree, section 7).

Dispatcher (step 3): after the limiter says slots are free and the ready list holds nothing that fits (all held, wrong role, or none), take the top ready task by priority, then age, for which `splittable` is true, and create the split task. One split per pass.

## 6. Steps, one PR each

## Phases
1. This plan (docs only), with the practitioner check (section 8).
2. Hub: contract, stub, migration, parent closing; tests for the closing rule, including a child that fails.
3. Dispatcher: `splittable`, the split task, the cap; tests on the fake harness.
4. Tree on the comms app (#2080): a parent shows its children, state per child.
Done when (card): a P2 task with a 3-step plan gets 3 sub-tasks that run on 3 runners at once in the harness, and the parent closes only after all 3. That test lands with step 3.

## 7. Risks
- Steps that look independent but are not (shared API, not shared file): the sub-task brief repeats the parent's goal and lists the sibling titles, and the reviewer checks the merged whole before the parent closes.
- Three PRs from one plan may conflict: the file-disjoint rule (section 2) is the guard.
- A hub change touches the contract everyone codes against: additive only (optional field), so old clients keep working.

## 8. Practitioner check (rule 7)
Reddit answered (r/ExperiencedDevs and r/devops; no thread covers parent/child joins directly, so the fit is weak). What carries over, and what the plan does with it:
- Cap the fan-out: one devops author cut a ~50 min suite to ~30 min with 6 parallel runs, and 8 broke a timing test. This fits the cap of 6 sub-tasks per parent (section 3); no change.
- Re-run only failed jobs, once, for infra flakes; re-running on every mid-batch change wasted hours. A failed sub-task is retried by the attempt limit alone, and the parent is re-checked once, when the last child ends (section 5); no change.
- Area tags missed real dependencies (about 45% of imports cross areas). This backs the risk in section 7: the file-disjoint rule is not enough, so the reviewer checks the merged whole before the parent closes; no change.
- Unreviewed agent output drifts from the spec and compounds over later tasks. Each sub-task brief repeats the parent's goal (section 7); no change.
- Guardrail: agents must not loosen or skip tests to hit a metric. A sub-task may not drop a test to finish; added to the sub-task brief in step 3.
Stack Exchange and GitHub searches are not available to a worker run; the design is also from the repo's own history (0138, 0147, 0158).
