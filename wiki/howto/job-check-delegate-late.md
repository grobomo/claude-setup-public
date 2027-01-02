# Job: check-delegate-late
<!-- Index: Job check-delegate-late || raises a pain for a delegate pending over 60 min, logs a daily measure (#4863) -->

- Does: reads tools/delegate-ledger --summary (cards are filed by the fast-lane file-delegate-cards, #4864). A delegate pending over 60 min raises one pain signal (kind delegate_pending_late, once per key). Once a day it appends the ledger summary to delegate-measure.log (the 24 h measure).
- When: every 15 min from the fast lane (clock-user-fast, timeout 10 s, runs inline).
- Reads/writes: delegate.jsonl in the state dir; delegate-late.alarmed, delegate-measure.t and delegate-measure.log.
- Log: its output line in the clock fast-lane log.
- Turn off: delete modules/clock/user-jobs-fast.d/check-delegate-late.json.
