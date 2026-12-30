# Lesson: a GitHub check with a conclusion is finished even when its status says in_progress, and every wait needs a time limit (#4310)
Topics: board-and-github workers

- GitHub can leave a job status at in_progress after it finished (PR 3777: 4 h stall). A conclusion is written only at the end, so test the conclusion first (tools/ci_state.py done()).
- Check only real enum values (GitHub's CheckConclusionState); a placeholder such as "NONE" in a fixture is no conclusion.
- Any loop that waits on an outside system needs a limit and a way out: here one rerun per head, then red (wiki/rca/0092-stale-check-status-stalls-review.md).
