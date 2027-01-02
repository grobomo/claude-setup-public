# Lesson: urgent work must carry its own full spec, because a draft waits on a planner that may never run (#5052)
Topics: workers board-and-github

The user's top priority was filed as `--draft --priority user` rows and sat 1231 min: the planner only runs when workers starve, and 204 queued cards meant it never did (RCA 0243). A priority flag raises a row in a queue; it does not start the step that turns a draft into a card. So `tools/delegate` now refuses a user or P0 draft without Plan:, Steps, Files and Done when.

Check: `bash tests/test_delegate_user_draft_gate.sh`.
Reusable: when a fast path depends on a trigger, check that the trigger fires under load, not only when idle.
