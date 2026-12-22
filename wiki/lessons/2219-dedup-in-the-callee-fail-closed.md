# Lesson: an action a loop may repeat must check for its own open result and fail closed when it cannot check (#2219)
Topics: board-and-github testing
<!-- Index: Lesson: dedup in the callee, fail closed (#2219) -->

A timestamped branch name made every queue-ask pass open another retire PR for the same card, because the card bounced back to Pending approval until the first PR merged. The fix lives in retire_steps itself (both callers get it) and asks gh for open retire-steps-* heads first. If gh fails, no PR this pass: a missed pass is retried next time, a flood of PRs each costs a full CI run.

Gotcha: match card numbers as whole "-" parts of the head name, so 2470 never covers 247. Every test with a fake gh must now answer `pr list` with `[]`, or the retire step fails closed.
