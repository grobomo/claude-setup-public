# 0153: a run's handoff is a journal entry, written by the runner
<!-- Index: 0153 Handoff is a journal entry (#1776) -->
Topics: workers

Status: accepted, 2026-12-21 (card #1776; decision 1 on #1728; plan wiki/plans/rebuild-phase-4.md step 3).

Context: many short `claude -p` runs must feel like one continuous session (the user, 2026-12-20, on the context-reset code). Each run ends with a structured handoff (status, summary, pain, questions). It must reach the next run's brief, the pain owner and the user.

Options:
1. A handoff file in the task's directory, read by the next run.
2. A hub journal entry of type `handoff`, written by the runner; the transcript summary as a second entry of type `session_state`.
3. `--resume` / `--continue` of the old session.

Choice: 2. `modules/runner/outcome.py` writes the entry before the lease ends; if the hub refuses it, the lease is released, never completed. `pain` becomes `POST /pain` (kind `run.pain`), each question a message to `user`. A `done` status is checked by the role's `done_check` command; a failing check stores `continue` (the model's word kept as `model_status`) and the check output, which the next brief shows. SESSION_STATE reuses `write-session-state.py` unchanged; a missing transcript is noted in the entry, never fatal.

Why: the journal is already what the brief reads (step 2), it survives a lost host, and it needs no contract change (the entry `type` is a free string in contract v2). Option 1 is lost with the run's directory; option 3 the plan rules out (context grows, no clean cut). Task state uses the routes the contract has: `done` completes the lease, `continue` and `blocked` release it; `blocked` lives in the handoff entry until a task-state route exists.
