# manager-hand-work-guard

A PreToolUse hook for the manager session only (#4380): the user said "stop doing anything by hand". It refuses hand work and says to file it with `tools/delegate`. Why and what stays allowed: `wiki/howto/manager-role.md`.

Parts:

- `deny-manager-hand-work.py`: the hook. Denies fetches of `pull/N/head` or `refs/qa/pr*`, `git worktree add`, `tools/run-local-tests`, `tools/run-mutation`, `tools/approve-pr`, `git commit` or `git push` in a repo, Edit/Write of files outside the temp dir, `~/.claude` and `~/.local/state`, and `tools/secretary say` carrying ` manager: changes `. Fails open on bad input. No bypass.
- `install-manager-hand-work-guard.sh`: adds the hook to the manager's `settings.json` (`remove` takes it out). Never run it for a worker.
- `README.md`: this file.

Test: `tests/test_deny_manager_hand_work.sh`.
