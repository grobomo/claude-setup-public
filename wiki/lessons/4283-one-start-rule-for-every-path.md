# Lesson: a side path that re-states the start rule drifts from it; call the shared rule instead (#4283)
Topics: board-and-github

The P0 borrow path wrote its own label check (worker-ok) after #830 had dropped it from the main rule, so borrows almost never happened. Reuse `for_workers` and the blocked/flag checks, and give each refusal its own idle letter so the drift shows in the heartbeat. See RCA 0089.
