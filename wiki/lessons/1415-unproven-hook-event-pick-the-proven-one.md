# Lesson: when a hook event's behaviour cannot be proven here, build on the event that is already proven and keep the switch in one constant (#1415)
Topics: deploy-and-services testing

The auto-recall plan (#1147) asked to prove that PreToolUse `additionalContext` reaches the model without a deny, else use PostToolUse. A worker's `claude -p` is not logged in, so the proof could not run. PostToolUse is already proven (remind-secretary-midturn.py), so recall-notes.py uses it, with a single `EVENT` constant to switch. The tests send a PreToolUse event and assert silence, so a switch is a visible change.

Check: after a manager can run `claude -p --settings` with a PreToolUse hook that prints `additionalContext`, ask for the value; if it arrives, set `EVENT` and flip test 9 in tests/test_recall_notes.sh.
