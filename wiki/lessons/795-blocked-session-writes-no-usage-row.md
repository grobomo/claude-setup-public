# Lesson: a log written by the thing that is blocked has a hole exactly when it matters (#795)

The usage CSV is written only by Claude's status line. When the manager hit the limit (2026-12-15) the status line stopped, so the CSV had no row for the blocked 64 minutes, and the scorer counted them as manager wait. Fix: the 5-minute wake check, which does not depend on Claude, reads the tmux pane and writes the row ("T,100,," or "T,,100,") when it shows "You've hit your session|weekly limit". Gotchas: the scorer skipped rows with an empty field (#271), so a partial row needed a rule (kept only when the filled field is 100 or more); spend and fast limits use similar text and must not match. Reusable: when a metric's writer can be blocked by the very condition measured, add a second writer outside it.

Check: `bash modules/claude/continuous-work/tests/test_start_claude_work.sh` (tests 18a-18f).
