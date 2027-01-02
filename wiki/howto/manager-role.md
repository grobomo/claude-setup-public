# Manager role: watch, file, delegate (#4380)
<!-- Index: Manager role: what the hand-work guard refuses and allows (#4380) -->

The user, 2026-12-30: "stop doing anything by hand!!!". The manager replaces the user: it watches signals, files cards and sits idle when all is well. Workers build, test and review. A hook enforces it (a rule in memory alone is a stopgap): `modules/claude/manager-hand-work-guard/deny-manager-hand-work.py`, installed only in the manager's settings, so workers and the auto reviewer are not affected.

Refused, with the answer "manager does not do this by hand: file it with tools/delegate":
- fetching `pull/N/head` or `refs/qa/pr*`, `git worktree add`
- `tools/run-local-tests`, `tools/run-mutation`, `tools/approve-pr`
- `git commit` or `git push` in a repo
- Edit or Write of repo files (anything outside the temp dir, `~/.claude`, `~/.local/state`)
- `tools/secretary say` whose text or `-F` file has ` manager: changes ` (a hand send-back of a PR)

Allowed: reading signals, logs and the wiki; drafts under the temp dir; memory; `tools/delegate`, `tools/board`, `tools/secretary`, `tools/answer-flag`, route-act.

No bypass. If the reviewer or a worker is down, that is a pain card: file it with `tools/delegate` (what is wrong, numbers, the decision) and wait.

Install (manager account only): `sh modules/claude/manager-hand-work-guard/install-manager-hand-work-guard.sh`. Remove: same with `remove`. Deploy keeps it installed (decision 0327): `tools/ensure-manager-hand-work-guard` runs after every deploy and re-adds a missing hook.

Shared RCA: written by the auto-reviewer card (#4369); it will be linked here when merged. Related: [lesson](../lessons/4380-guard-hand-work-with-a-hook.md).

## Nudge for the gray zone (#4683)

The deny guard refuses only clear hand work. `nudge-manager-hand-work.py` (same folder, installed by the same script) never blocks: the first time per session the manager reads a CI log, greps repo code or writes PR review text, it adds "can a tool or a worker do it?" as context. `tools/count-hand-chores` lists nudges per day. `tools/check-item-text-no-hand-work` (run by the tests) fails when a tool queues a secretary item that asks for hand work.
