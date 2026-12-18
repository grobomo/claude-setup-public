# Lesson: a live label must be checked before a stale snapshot tag, or a handed-off card is re-taken (#1292)

The board snapshot lags behind a raw label edit. `board is-open --manager` let the snapshot {claude} tag return 0 before it looked at the live worker-ok label, so the #545 timer kept re-taking a card that had just been handed to a worker. Rule: in a gate, test the live (fresh) signal first, and let only an explicit claim (the manager label) beat it. Test each ordering: label and tag together, manager label and tag, tag alone.

Topics: board-and-github workers
