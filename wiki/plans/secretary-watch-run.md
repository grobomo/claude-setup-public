# Plan: secretary notices deploy approvals (#180)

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
