# Lesson: a bot that opens PRs must also own them: rebase on conflict, close when stale (#4063)
Topics: board-and-github shell-and-scripts

update-wiki-daily opened one PR per day and never looked at it again. PR 3586 sat 4 h on one conflict and blocked two split items that touched the same files (RCA 0037, #3957). The fix is an owner loop at the start of each run: list the bot's open PRs (by head-branch prefix), close any older than a limit with a reason comment, and rebase a conflicting one onto main once, in a temp worktree, pushed with `--force-with-lease=REF:SHA` so a human push in between is never overwritten. A rebase that stops is aborted and the PR closed: the next run opens a fresh one from main.

Gotchas:
- Every gh or git failure in the loop logs one line and moves on; the loop must never stop the bot's real job.
- `git worktree remove --force` also drops a stopped rebase's state (it lives under the worktree's admin dir), so a mutation that drops `rebase --abort` is not caught. The abort is still the clean step.
- Test with real branches in a bare repo plus an `update` hook that logs each pushed ref: it counts pushes exactly.

Check: `bash tests/test_clock_job_update-wiki-daily.sh` (owner-loop cases).
