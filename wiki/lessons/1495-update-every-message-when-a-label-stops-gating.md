# Lesson: once a label stops gating, every message that says to add it must change too (#1495)
Topics: board-and-github workers

Since #830 `manager` wins over `worker-ok`, but the router note and the L2 dispatch still told people to add `worker-ok`. On #1374 the dispatch added it, nothing happened, and the card sat held for 5 hours.

- When a rule changes, grep for the old advice (`grep -rn "add-label worker-ok"`) and fix every text, log line and bot action in the same PR.
- A bot that applies a label should check what the label does now, not what it used to do.
