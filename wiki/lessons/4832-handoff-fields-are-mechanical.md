# Lesson: a handoff that must be complete is built from session state and refused when a field is empty (#4832)
Topics: workers testing

A handoff Claude writes by hand is skipped exactly when it is needed (compaction, a kill). Take the fields from the transcript and the task line in the PreCompact hook, and refuse an incomplete set, so a missing piece shows up as a log line instead of a vague note. In the test, a facts line count is a fragile check: the RESUME block is line 3 (after the header and Mode line), not line 2; check the position you designed.

Check: bash modules/claude/continuous-work/tests/test_handoff_fields_first.sh
