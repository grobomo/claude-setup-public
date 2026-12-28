# Lesson: a worker run must never poll; end the turn and let claude -p wait (#2143)
Topics: workers

Polling a background push or another worker's branch burned 39 and 43 min of 60 (#2130). After a background push, do not poll: write the PR body and end the turn, because `claude -p` waits for the background task and wakes the model with its notice; a card that needs another worker's branch is blocked, so flag it.

Update (#3773): the "claude -p waits for the background task" part was wrong for the push. tools/push-and-open-pr starts a setsid nohup job, which claude -p does not track, so no notice ever came and a refused push was lost. The run now calls `tools/push-and-open-pr --wait STATUSFILE` in the foreground (bounded, exit 3 = run it again). Any other polling (sleep loops, git ls-remote) is still banned.
