# 0056: retire tools/ship; ship by pull request only (#287)
<!-- Index: 0056 Retire tools/ship; PRs only (#287) || accepted -->

Status: accepted 2026-12-14. Part of plan step 4a in [workers-do-all-work.md](../plans/workers-do-all-work.md), under decision [0052](0052-workers-have-full-control.md).

## Context
tools/ship compared blob hashes and pushed a non-git folder with push-folder-to-github.py. Step 4b turns the live tree into a git clone, where that cannot work. Workers already ship by PR (CI, then tools/self-merge-pr).

## Options
1. Delete tools/ship and its tests only. Loses the local test step: 34 test commands in the conf are not run by CI.
2. Delete ship and push-folder-to-github.py; keep the path -> test map as tools/local-tests.conf and run it with a small tools/run-local-tests against `git diff`.
3. Port every ship step (restart, board move, RCA gate) into a new tool. Too big for one reviewable PR.

## Choice
Option 2.

## Where each ship step goes
- Push and CI wait: a PR plus `gh pr checks --watch` and tools/self-merge-pr.
- Local tests: tools/run-local-tests (this change).
- Private-data scan and its Haiku review hook: CI (scan-private-data.yml). The hook only fired on `tools/ship --plan` and now never fires.
- Shellcheck: CI already runs it.
- Restart of services after a change: step 4c (deploy timer).
- Board move on "done #N": the PR body closes the card; a worker does it by hand.
- RCA gate for fix/bug messages (decision 0038): NOT replaced yet. Until a CI check exists, the reviewer checks the PR body for an RCA line. Follow-up card needed.

## Left for follow-ups (not touched here)
Code that waits for a running ship (keep-working-on-stop.py, stop-all-claude, health-checks, their tests) stays: it matches no process now, so it is dead but harmless, and two of those paths are guarded. Remove them in one cleanup card. Old wiki pages keep their history text.
