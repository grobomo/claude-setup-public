# Lesson: summarize a transcript from its tool calls, not with a model (#4656)
Topics: shell-and-scripts testing

The manager transcript has structured Bash tool_use records. Grouping them by the task line #N, delegate keys and named cards is deterministic, free and testable with a fixture. Keep a per-file line mark and save it only after the post succeeds, so a failed post is retried and an idle hour posts nothing.
