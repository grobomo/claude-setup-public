# RCA: daily reflection Not filed line drops the evidence gate's reason
<!-- Index: RCA: daily reflection Not filed line drops the evidence gate's reason || #4563 -->

## Symptom
daily reflection Not filed line drops the evidence gate's reason

## Timeline
- #3478: Not filed lines switched to first_line(stderr) so a cut never starts mid-path.
- 2026-12-30: secretary item 9152 lists two scorecard proposals ending "refused by the evidence gate (#1607):" with no reason. claim-gate.log: 11132 refused events, 0 reason lines.

## Cause chain (5 whys)
1. The Not filed line had no reason: first_line keeps the gate's header only.
2. The gate prints a header, then the reasons on later lines (tools/claim_gate.py require).
3. #3478 was tested on a one-line stderr, not the gate's real output.
4. The log also stored only a count (n), so the reason was lost twice.
5. The real reason for the two refusals is not recoverable: nothing recorded it. They will show once the log keeps reasons.

## Why tests missed it
The test fed a hand-made stderr. Lesson: feed a test the real output of the producer, not your picture of it.

## Why nobody noticed sooner (missing alarm?)
No check that a refused event has a reason. The new test covers the log line.

## Fix
gate_reason() keeps the header plus the first reason line, whole. claim_gate.log now records up to 3 reasons (300 chars each). Test: tests/test_daily_reflection_gate_reason.sh.

## Prevention
The test runs the real claim_gate.require and fails if the reason is dropped (mutation back to first_line is caught).
