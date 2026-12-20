# Lesson: inject notes from a PostToolUse hook; keep the hook's own budget small and tested with a fake finder (#1415)
Topics: workers testing

The plan wanted PreToolUse `additionalContext`. The docs list it, but nothing here proves it reaches the model without a deny, while PostToolUse is proven by remind-secretary-midturn.py. Take the proven event; a hook that adds context needs: a hard cap, a once-per-session dedup file, an off switch, and fail-open on every error. The first cap (700 chars) silently dropped the decisions, because the lessons filled it: test the cap with both kinds of note present.

Check: `bash modules/claude/continuous-work/tests/test_recall_notes.sh`.
