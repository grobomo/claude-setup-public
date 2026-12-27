# Lesson: before undoing a "stray" edit a review flags, run the test the commit message names; it may be the fix for a red main (#3525)
Topics: testing review

The review of #3139 asked to undo a `gated-voice-ok` marker as unrelated. Undoing it made tests/test_posters_exempt_voice.py fail, and the same test failed on main just before #3139: the planner says with the gated `L4 planner` voice. The marker was a real fix; the PR only needed to say so. Check: revert in a worktree, run the named test, then decide.
