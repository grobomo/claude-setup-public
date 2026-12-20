# Plan: secretary notices deploy approvals (#180)
<!-- Index: Secretary watches deploy runs (#180) || live -->

Status: done 2026-12-14 (#180 watch-run; #424 auto-watch of dispatched runs; #430 gsu runs + pending list; worker wake #437). Not built (split follow-up): the pending list in the app or status line (S).

Ask (#180): when a CI run waits for an approval (deploy environment), the secretary should notice by itself that it was approved and finished, instead of me polling.

## Research
- GitHub REST: a workflow run has `status` (`waiting`, `queued`, `in_progress`, `completed`, ...) and `conclusion` ([docs](https://docs.github.com/en/rest/actions/workflow-runs)). `waiting` means a deployment protection rule holds it.
- No webhook here (no public endpoint), so poll on the existing secretary timer: one `gh api` call per watched run.

## Choice
- `secretary watch-run RUNREPO RUNID #N`: stores the run with its current status.
- Each collect checks open watches:
  - leaves `waiting` -> item "run N approved, now STATUS";
  - `completed` -> item "run N finished: CONCLUSION", watch ends;
  - older than 7 days -> watch ends silently.
- Items go to the issue like other secretary items. The key `run:REPO:ID:STATUS` dedups them; it is a backstop only, since the state checks already prevent repeats (a mutant that breaks the key survives the tests, accepted).

## Tests
`tests/test_secretary_runs.sh`, R1-R12, with a fake `gh`. Mutants killed: approval not reported (R11), finish not reported (R12), watch never ends (R10).

## Undo
Revert the commit; the `runs` table is unused afterwards (harmless).

## #424: every dispatched run is watched, result on the card
Ask (#424, from #319): a deploy run that a card waits on should report on that card by itself. The dry run 49385514717 failed at 15:20; I learned at 15:35. The cause is the same as the Lesson in wiki/lessons.md ("register the run with watch-run"): watching needs a manual step, and it was missed again. A rule that needs remembering failed twice, so the fix is to stop needing it.

Choice:
- Each collect lists the `workflow_dispatch` runs of every watched repo created in the last `RUN_DISCOVER_MIN` (60) minutes: one `gh api repos/R/actions/runs?event=workflow_dispatch&created=>=T` call per repo ([docs](https://docs.github.com/en/rest/actions/workflow-runs#list-workflow-runs-for-a-repository): `event` and `created` filters). A run not yet in `runs` is watched with no card (issue 0).
- `watch-run` on a run that is already watched (not done) links it to the card instead of adding a second row.
- Approved or finished, with a card: the item as before, plus a `[router]` comment on the card through the outbox (the same tick's relay posts it, so within one 2-min timer tick). `[router]` is one of our tags, so collect never reads it back as the user's.
- With no card: an `alert` item (local, nothing posted) that says how to link it. The manager still learns at once.
- The comment is queued only when the item is new (same `run:REPO:ID:STATUS` key), so two rows for one run never post twice.

Not done here (follow-ups): waking the owner worker instead of the manager; a faster wake than the secretary's 2-min quiet rule (worst case about 6 min from finish to wake, the comment on the card comes first).

Tests: `tests/test_secretary_runs.sh` R13-R19.

## #430: pending steps list, gsu runs, wake without the quiet rule (step 2 of #424)
Ask (#430): track gsu runs like deploy runs; one list of pending steps; wake whoever waits when one ends, skipping the 2-min quiet rule.

Choice (smallest design on what exists):
- gsu runs are rows in the same `runs` table (run_repo `gsu`, run id = the digits of the folder name). `watch-gsu-runs.py` (already polls the logs each minute) calls `secretary gsu-run RUN #N` while a run is unfinished and `secretary gsu-done RUN ok|failed #N` at the end. Both are idempotent. `check_runs` ignores gsu rows (no GitHub call) except to expire them after 7 days.
- `secretary pending` prints the list (deploy and gsu, with the card). `secretary status` gains `steps N, urgent M` (before `stale marks`, so old parsers still match).
- Finish: gsu ok adds a `run` item on the card (deploy runs already do); a failed gsu run keeps its `gsu-fail` item. `urgent` counts ready `run` and `gsu-fail` items not held for a worker; `wake-idle-claude.sh` wakes at once when urgent > 0 (no 2-min quiet wait, no 5-min cap). The manager reads it through `next`.
- Owner worker: a `run` item on a routed card is held for its worker and handed over by `secretary answers WORKER` (existing #295 path). That already carries the finish to the worker; this PR adds no new worker wake.

Not done (split): the list in the app or status line (reads `secretary pending`). The worker wake was done in #437: the router starts a short `--wake` run for an idle owner (see wiki/lessons/437-wake-a-worker-by-starting-a-run.md).

Undo: revert the commit; gsu rows in `runs` are harmless.
