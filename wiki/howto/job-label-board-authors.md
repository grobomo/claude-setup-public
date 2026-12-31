# Job: label-board-authors
<!-- Index: Job label-board-authors || daily by-user / by-claude / author-unsure labels on board items (#3084) -->

- Does: reads every board issue and PR, labels unlabelled ones by author with tools/label-board-authors (rules in decision 0310), and posts the all-time counts once on card 3084.
- When: daily at 04:10 from clock-user-jobs (timeout 120 s).
- Reads/writes: reads the board with gh; adds labels (creates missing ones); keeps a marker file so the counts post once.
- Log: its output lines in the cleanups log (one line per item labelled, then the counts).
- Turn off: delete modules/clock/user-jobs.d/label-board-authors.json.
