# Lesson: data about the user's mood is private state, never a repo file (#4446)
Topics: security shell-and-scripts

Scoring chat messages makes a log that quotes the user. Write it with `os.open(..., 0o600)` plus `fchmod` (umask can loosen a create mode only on create; an old file keeps its mode), in the state dir, and keep quotes short. Test the mode and that nothing else is written outside the state dir.

Check: `python3 -I tests/test_score_user_messages.py`.
