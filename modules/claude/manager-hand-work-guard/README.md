# manager-hand-work-guard

A PreToolUse hook for the manager session only (#4380): the user said "stop doing anything by hand". It refuses hand work and says to file it with `tools/delegate`. Why and what stays allowed: `wiki/howto/manager-role.md`.

Parts:

- `deny-manager-hand-work.py`: the hook. Denies fetches of `pull/N/head` or `refs/qa/pr*`, `git worktree add`, `tools/run-local-tests`, `tools/run-mutation`, `tools/approve-pr`, `git commit` or `git push` in a repo, Edit/Write of files outside the temp dir, `~/.claude` and `~/.local/state`, and `tools/secretary say` carrying ` manager: changes `. Fails open on bad input. No bypass.
- `nudge-manager-hand-work.py`: a second hook that never blocks (#4683). For a gray-zone chore (`gh run view --log`, `gh run download`, grep or `sed -n` over `tools/` `modules/` `tests/`, `gh pr review`, `gh pr comment`) it adds context asking whether a tool or worker can do it, once per chore kind per session. Each nudge is one line in `~/.local/state/manager-nudge/nudges.log`; `tools/count-hand-chores` prints them per day.
- `deny-chore-hand-work.py`: the chore gate (#5403, plan `wiki/plans/scheduled-chore-agents.md`). Reads the `given` items of the secretary DB (read only); a given `review` item means the deep-github-review chore. If `tools/chore-agent --list` has an agent for it, a Bash call that is the chore's own work (`gh pr|issue|run|api|search`, `tools/github-review-report`) is refused (exit 2): "a chore agent owns this: run tools/chore-agent KIND". A kind with no agent is never refused (the nudge only), so the manager always has a path. Fails open. To cover a new agent kind, add a row to `MAP` in the hook.
- `install-manager-hand-work-guard.sh`: adds the hook to the manager's `settings.json` (`remove` takes it out). Never run it for a worker.
- `../../../tools/ensure-manager-hand-work-guard`: the drift check deploy-main runs; re-adds a missing hook.
- `README.md`: this file.

Tests: `tests/test_deny_manager_hand_work.sh`, `tests/test_deny_chore_hand_work.sh`, `tests/test_nudge_manager_hand_work.sh` (also runs `tools/check-item-text-no-hand-work`, which fails when a tool's secretary item text asks the manager to review, fix or take over by hand; its allow list is `tools/hand-work-item-text.allow`).
