# Lesson: when a hook event's behaviour cannot be proven here, build on the event that is already proven and keep the switch in one constant (#1415)
Topics: deploy-and-services testing

The auto-recall plan (#1147) asked to prove that PreToolUse `additionalContext` reaches the model without a deny, else use PostToolUse. A worker's `claude -p` is not logged in, so the proof could not run. PostToolUse is already proven (remind-secretary-midturn.py), so recall-notes.py uses it, with a single `EVENT` constant to switch. The tests send a PreToolUse event and assert silence, so a switch is a visible change.

Check: after a manager can run `claude -p --settings` with a PreToolUse hook that prints `additionalContext`, ask for the value; if it arrives, set `EVENT` and flip test 9 in tests/test_recall_notes.sh.

Second finding (#1415): the search tool needs about 25 s to build its index on a cold cache, so a hook with a 5 s timeout never finishes the build and stays silent forever. The hook now builds the index in a detached process after a timeout (at most one per 2 min) and passes its own STATE dir to the tool (the hook reads STATE_DIR, the tool CLAUDE_SETUP_STATE). Any hook that calls a cached tool must prove it on a cold cache, not only a warm one.
