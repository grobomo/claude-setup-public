# Lesson: a new guard needs a sweep of its machine callers (#766)

Date: 2026-12-16. Source: #761 added an ambiguity guard to `secretary say`; board, approval-queue and hand-merge-pr still passed a bare `#N`, so 6 of 8 QA notes were refused.

**Lesson:** when a guard refuses an input form, grep every machine caller (`tools/`, `modules/`) in the same PR and move them to the safe form. Keep the guard for hand-typed input; fix the callers, not the guard. Add a grep test so a new caller cannot reintroduce the old form.

Check: `bash tests/test_say_full_form.sh` passes; on the old code it fails (G1 lists the bare callers).
