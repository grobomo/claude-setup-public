# Lesson: a status line must match what the system really does (#875)

The board said "waiting for RAM" for a shadow-mode admission row, but shadow only logs: the card still starts. The line was untrue. Also the line sat on the top worker-ok card, but the router stopped needing worker-ok (decision 0087), so it named a card the router never picks next.

Rule: before a UI line states a fact, read the code that makes the fact true (enforced vs shadow, which cards the router picks) and reuse its rule. Say "would wait" for what is only logged.

Check: test both row kinds (`admission`, `admission-shadow`) and a card-pick row with `manager` and `blocked` labels.
