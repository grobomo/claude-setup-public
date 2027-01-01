# Lesson: a deterministic validator refusal needs a different retry, not the same one (#4785)
Topics: testing board-and-github

Retrying the same input after a validator refusal repeats it. Feed the refusal reason back once, then repair the output (redact the span) instead of failing. Keep the raw output privately so the cause is visible.
