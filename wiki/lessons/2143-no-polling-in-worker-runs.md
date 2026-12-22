# Lesson: a worker run must never poll; end the turn and let claude -p wait (#2143)
Topics: workers

Polling a background push or another worker's branch burned 39 and 43 min of 60 (#2130). After a background push, do not poll: write the PR body and end the turn, because `claude -p` waits for the background task and wakes the model with its notice; a card that needs another worker's branch is blocked, so flag it.
