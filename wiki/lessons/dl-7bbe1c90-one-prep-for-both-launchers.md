# Lesson: a step written inline in one launcher never reaches the other, so keep run-start steps in one shared script with a parity test (#4125)
Topics: workers shell-and-scripts testing

Remote worker runs start from worker-launch, which is root-installed (lesson 814) and only does `cd` and `exec claude`. The six cleaning steps lived inline in tools/route-start's run head, so remote hosts never ran them (RCA 0044: a second host ran out of inodes from old worktrees and stale /tmp entries).

What works with no root: the repo's `.claude/settings.json` SessionStart hook calls `tools/run-worker-start-prep --hook`. The script acts only when `CLAUDE_WORKER_RUN=1` is set (worker-launch sets it on a remote run; it is not inferred from `claude -p`, because the manager host runs many headless helpers that would start the prep, #4125 review) and `WORKER_PREP_DONE` is not set (route-start sets it, so a local run does not do the steps twice). tests/test_run_worker_start_prep_parity.sh fails when a path in route-start's head is neither in the shared script nor on the allowlist with a reason.

Check: `bash tests/test_run_worker_start_prep_parity.sh`.
