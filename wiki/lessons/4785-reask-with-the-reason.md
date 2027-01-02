# Lesson: a deterministic validator refusal needs a different retry, not the same one (#4785)
Topics: testing board-and-github

Retrying the same input after a validator refusal repeats it. Feed the refusal reason back once. Never repair the output to make the check pass: that turns a refusal into a pass.
